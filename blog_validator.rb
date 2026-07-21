#!/usr/bin/env ruby

require 'uri'

# BlogValidator performs lightweight quality checks on blog entries
# parsed from README.md before the OPML generation step runs.
#
# It intentionally does NOT modify source data or block generation of
# valid entries — it only reports issues so contributors can fix them.
#
# A "blog entry" is expected to be a Hash-like object (or Struct) that
# responds to :name and :web_url. This keeps the validator decoupled
# from the specific Struct used inside generate_opml.rb.
module BlogValidator
  # A single validation problem detected in the dataset.
  Issue = Struct.new(:kind, :name, :web_url, :message) do
    def to_s
      "[#{kind}] #{name.to_s.empty? ? '<no name>' : name} " \
        "#{web_url.to_s.empty? ? '' : "(#{web_url})"} - #{message}"
    end
  end

  # Kinds of issues the validator can report. Kept as a small, closed
  # set so callers can filter or group by kind if desired.
  ISSUE_KINDS = %i[
    missing_name
    missing_url
    invalid_url
    duplicate_url
    duplicate_name
  ].freeze

  module_function

  # Validate an Array of blog entries. Each entry must respond to
  # :name and :web_url. Returns an Array of Issue instances (empty if
  # everything looks fine).
  def validate(entries)
    issues = []
    issues.concat(check_missing_fields(entries))
    issues.concat(check_invalid_urls(entries))
    issues.concat(check_duplicates(entries))
    issues
  end

  # Convenience: format issues as human-readable lines and return a
  # single String. Callers can `puts` this directly.
  def format_report(issues)
    return 'No validation issues found.' if issues.empty?

    lines = ["Validation report: #{issues.count} issue(s) found"]
    lines << ('=' * lines.first.length)
    grouped = issues.group_by(&:kind)
    ISSUE_KINDS.each do |kind|
      next unless grouped[kind]

      lines << ''
      lines << "#{kind} (#{grouped[kind].count}):"
      grouped[kind].each { |issue| lines << "  - #{issue}" }
    end
    lines.join("\n")
  end

  # Normalize a URL so obvious duplicates (trailing slash, casing on
  # scheme/host, http vs https) collapse to the same key. This is
  # intentionally conservative — it does not follow redirects or drop
  # meaningful query strings.
  def normalize_url(url)
    return nil if url.nil? || url.strip.empty?

    stripped = url.strip
    begin
      uri = URI.parse(stripped)
    rescue URI::InvalidURIError
      return stripped.downcase
    end

    scheme = (uri.scheme || 'http').downcase
    scheme = 'http' if scheme == 'https' # collapse http/https for dedupe
    host = uri.host&.downcase&.sub(/^www\./, '')
    path = (uri.path || '').chomp('/')
    key = "#{scheme}://#{host}#{path}"
    key = "#{key}?#{uri.query}" if uri.query && !uri.query.empty?
    key
  end

  # --- internal helpers -------------------------------------------------

  def check_missing_fields(entries)
    issues = []
    entries.each do |entry|
      name = entry.respond_to?(:name) ? entry.name : nil
      url  = entry.respond_to?(:web_url) ? entry.web_url : nil

      if name.nil? || name.to_s.strip.empty?
        issues << Issue.new(:missing_name, name, url, 'blog name is missing')
      end

      if url.nil? || url.to_s.strip.empty?
        issues << Issue.new(:missing_url, name, url, 'blog URL is missing')
      end
    end
    issues
  end

  def check_invalid_urls(entries)
    issues = []
    entries.each do |entry|
      url = entry.respond_to?(:web_url) ? entry.web_url : nil
      next if url.nil? || url.to_s.strip.empty?

      unless valid_url?(url)
        name = entry.respond_to?(:name) ? entry.name : nil
        issues << Issue.new(:invalid_url, name, url, 'URL is not a valid http(s) URL')
      end
    end
    issues
  end

  def check_duplicates(entries)
    issues = []
    url_seen = {}
    name_seen = {}

    entries.each do |entry|
      name = entry.respond_to?(:name) ? entry.name : nil
      url  = entry.respond_to?(:web_url) ? entry.web_url : nil

      if url && !url.to_s.strip.empty?
        key = normalize_url(url)
        if key && url_seen.key?(key)
          issues << Issue.new(
            :duplicate_url, name, url,
            "duplicate URL (also used by '#{url_seen[key]}')"
          )
        else
          url_seen[key] = name if key
        end
      end

      if name && !name.to_s.strip.empty?
        key = name.to_s.strip.downcase
        if name_seen.key?(key)
          issues << Issue.new(
            :duplicate_name, name, url,
            "duplicate blog name (previously seen at '#{name_seen[key]}')"
          )
        else
          name_seen[key] = url
        end
      end
    end
    issues
  end

  # Consider a URL valid when it parses as HTTP(S) and has a host with
  # a dot (rules out things like "http://localhost" being counted, but
  # also rules out obvious typos like "htp:/example").
  def valid_url?(url)
    uri = URI.parse(url.to_s.strip)
    return false unless uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
    return false if uri.host.nil? || uri.host.empty?
    return false unless uri.host.include?('.')

    true
  rescue URI::InvalidURIError
    false
  end
end
