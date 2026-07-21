#!/usr/bin/env ruby

require 'uri'

# BlogValidator performs lightweight, dependency-free quality checks on the
# blog entries parsed from README.md before the OPML file is generated.
#
# It never modifies the source data. It only inspects the (name, web_url)
# pairings and reports problems so that valid entries can still be generated
# while contributors get clear, actionable feedback about invalid ones.
#
# Usage:
#   entries = [{ name: 'Airbnb', web_url: 'https://medium.com/airbnb-engineering' }]
#   result = BlogValidator.validate(entries)
#   result.valid?        # => true / false
#   result.issues        # => array of BlogValidator::Issue
#   puts result.report   # => human readable summary
module BlogValidator
  # A single problem found in the dataset. `severity` is either :error (the
  # entry is unusable) or :warning (the entry is usable but likely a mistake).
  Issue = Struct.new(:severity, :type, :message, :name, :web_url, keyword_init: true)

  # Aggregated outcome of validating a list of entries.
  class Result
    attr_reader :issues, :entry_count

    def initialize(issues, entry_count)
      @issues = issues
      @entry_count = entry_count
    end

    def errors
      @issues.select { |i| i.severity == :error }
    end

    def warnings
      @issues.select { |i| i.severity == :warning }
    end

    # The dataset is considered valid when no errors are present. Warnings do
    # not make the dataset invalid so that generation is never blocked for
    # entries that are merely suspicious.
    def valid?
      errors.empty?
    end

    # A human readable, contributor-friendly summary of everything found.
    def report
      lines = []
      lines << 'Blog Validation & Quality Check'
      lines << '==================================================='
      lines << "Checked #{entry_count} blog #{plural(entry_count, 'entry', 'entries')}."
      lines << "Found #{errors.count} #{plural(errors.count, 'error', 'errors')} " \
               "and #{warnings.count} #{plural(warnings.count, 'warning', 'warnings')}."

      unless @issues.empty?
        lines << '---------------------------------------------------'
        @issues.each do |issue|
          label = issue.severity == :error ? 'ERROR' : 'WARN '
          subject = issue.name.nil? || issue.name.empty? ? '(no name)' : issue.name
          lines << "[#{label}] #{subject}: #{issue.message}"
        end
      end

      lines << '==================================================='
      lines.join("\n")
    end

    private

    def plural(count, singular, plural)
      count == 1 ? singular : plural
    end
  end

  URL_SCHEMES = %w[http https].freeze

  module_function

  # Validate a list of entries.
  #
  # Each entry may be a Hash with :name / :web_url keys or any object that
  # responds to #name and #web_url (such as the Struct::Blog used by the
  # generation script). Returns a Result.
  def validate(entries)
    normalized = entries.map { |entry| normalize_entry(entry) }

    issues = []
    issues.concat(field_issues(normalized))
    issues.concat(duplicate_issues(normalized))

    Result.new(issues, normalized.length)
  end

  # Convert an arbitrary entry into a plain { name:, web_url: } hash so the
  # rest of the validator does not care whether it was given a Struct or Hash.
  def normalize_entry(entry)
    if entry.is_a?(Hash)
      { name: value_of(entry[:name] || entry['name']),
        web_url: value_of(entry[:web_url] || entry['web_url']) }
    else
      { name: value_of(entry.respond_to?(:name) ? entry.name : nil),
        web_url: value_of(entry.respond_to?(:web_url) ? entry.web_url : nil) }
    end
  end

  def value_of(raw)
    raw.nil? ? nil : raw.to_s.strip
  end

  # Per-entry checks: missing name, missing url, invalid url.
  def field_issues(entries)
    issues = []

    entries.each do |entry|
      name = entry[:name]
      web_url = entry[:web_url]

      if name.nil? || name.empty?
        issues << Issue.new(severity: :error, type: :missing_name,
                            message: 'Blog name is missing.',
                            name: name, web_url: web_url)
      end

      if web_url.nil? || web_url.empty?
        issues << Issue.new(severity: :error, type: :missing_url,
                            message: 'Blog URL is missing.',
                            name: name, web_url: web_url)
      elsif !valid_url?(web_url)
        issues << Issue.new(severity: :error, type: :invalid_url,
                            message: "Blog URL is not a valid http(s) URL: #{web_url}",
                            name: name, web_url: web_url)
      end
    end

    issues
  end

  # Cross-entry checks: duplicate URLs and duplicate names.
  def duplicate_issues(entries)
    issues = []

    issues.concat(
      duplicates_for(entries, :web_url, :duplicate_url) do |value|
        normalize_url(value)
      end
    )

    issues.concat(
      duplicates_for(entries, :name, :duplicate_name) do |value|
        value.downcase
      end
    )

    issues
  end

  # Generic duplicate detector. Groups entries by a normalized key and emits a
  # warning for every entry that shares its key with another entry.
  def duplicates_for(entries, field, type)
    grouped = Hash.new { |hash, key| hash[key] = [] }

    entries.each do |entry|
      raw = entry[field]
      next if raw.nil? || raw.empty?

      key = yield(raw)
      grouped[key] << entry
    end

    issues = []
    grouped.each_value do |group|
      next if group.length < 2

      group.each do |entry|
        issues << Issue.new(
          severity: :warning,
          type: type,
          message: "Duplicate #{field == :web_url ? 'URL' : 'name'} " \
                   "shared by #{group.length} entries: #{entry[field]}",
          name: entry[:name],
          web_url: entry[:web_url]
        )
      end
    end

    issues
  end

  # A URL is valid when it parses, uses http/https, and has a host.
  def valid_url?(url)
    parsed = URI.parse(url)
    URL_SCHEMES.include?(parsed.scheme) && !parsed.host.nil? && !parsed.host.empty?
  rescue URI::InvalidURIError
    false
  end

  # Normalize a URL for duplicate detection so trivial differences (scheme,
  # trailing slash, case, "www.") do not hide genuine duplicates.
  def normalize_url(url)
    parsed = URI.parse(url.strip)
    host = (parsed.host || '').downcase.sub(/\Awww\./, '')
    path = (parsed.path || '').chomp('/')
    query = parsed.query.nil? || parsed.query.empty? ? '' : "?#{parsed.query}"
    "#{host}#{path}#{query}"
  rescue URI::InvalidURIError
    url.strip.downcase
  end
end
