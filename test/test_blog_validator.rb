#!/usr/bin/env ruby

# Tests for BlogValidator. Uses only the Ruby stdlib (minitest) so no
# new dependency is introduced. Run with:
#   ruby test/test_blog_validator.rb

require 'minitest/autorun'
require_relative '../blog_validator'

Entry = Struct.new(:name, :web_url) unless defined?(Entry)

class BlogValidatorTest < Minitest::Test
  # -- missing fields --------------------------------------------------

  def test_detects_missing_name
    issues = BlogValidator.validate([Entry.new(nil, 'https://example.com/blog')])
    kinds = issues.map(&:kind)
    assert_includes kinds, :missing_name
  end

  def test_detects_blank_name
    issues = BlogValidator.validate([Entry.new('   ', 'https://example.com/blog')])
    kinds = issues.map(&:kind)
    assert_includes kinds, :missing_name
  end

  def test_detects_missing_url
    issues = BlogValidator.validate([Entry.new('Example', nil)])
    kinds = issues.map(&:kind)
    assert_includes kinds, :missing_url
  end

  def test_detects_blank_url
    issues = BlogValidator.validate([Entry.new('Example', '')])
    kinds = issues.map(&:kind)
    assert_includes kinds, :missing_url
  end

  # -- invalid URLs ---------------------------------------------------

  def test_detects_invalid_url_scheme
    issues = BlogValidator.validate([Entry.new('Example', 'ftp://example.com/blog')])
    assert(issues.any? { |i| i.kind == :invalid_url })
  end

  def test_detects_malformed_url
    issues = BlogValidator.validate([Entry.new('Example', 'htp:/not a url')])
    assert(issues.any? { |i| i.kind == :invalid_url })
  end

  def test_detects_host_without_dot
    issues = BlogValidator.validate([Entry.new('Example', 'http://localhost/blog')])
    assert(issues.any? { |i| i.kind == :invalid_url })
  end

  def test_accepts_valid_https_url
    issues = BlogValidator.validate([Entry.new('Example', 'https://example.com/blog')])
    refute(issues.any? { |i| i.kind == :invalid_url })
  end

  def test_accepts_url_with_query_string
    issues = BlogValidator.validate(
      [Entry.new('Example', 'https://example.com/blog?category=eng&page=1')]
    )
    refute(issues.any? { |i| i.kind == :invalid_url })
  end

  # -- duplicates -----------------------------------------------------

  def test_detects_exact_duplicate_urls
    entries = [
      Entry.new('First',  'https://example.com/blog'),
      Entry.new('Second', 'https://example.com/blog')
    ]
    kinds = BlogValidator.validate(entries).map(&:kind)
    assert_includes kinds, :duplicate_url
  end

  def test_detects_duplicate_urls_across_trailing_slash
    entries = [
      Entry.new('First',  'https://example.com/blog'),
      Entry.new('Second', 'https://example.com/blog/')
    ]
    kinds = BlogValidator.validate(entries).map(&:kind)
    assert_includes kinds, :duplicate_url
  end

  def test_detects_duplicate_urls_across_http_https
    entries = [
      Entry.new('First',  'http://example.com/blog'),
      Entry.new('Second', 'https://example.com/blog')
    ]
    kinds = BlogValidator.validate(entries).map(&:kind)
    assert_includes kinds, :duplicate_url
  end

  def test_detects_duplicate_urls_across_www
    entries = [
      Entry.new('First',  'https://example.com/blog'),
      Entry.new('Second', 'https://www.example.com/blog')
    ]
    kinds = BlogValidator.validate(entries).map(&:kind)
    assert_includes kinds, :duplicate_url
  end

  def test_detects_duplicate_names_case_insensitive
    entries = [
      Entry.new('Example', 'https://example.com/blog'),
      Entry.new('EXAMPLE', 'https://other.com/blog')
    ]
    kinds = BlogValidator.validate(entries).map(&:kind)
    assert_includes kinds, :duplicate_name
  end

  def test_does_not_flag_distinct_blogs
    entries = [
      Entry.new('Alpha', 'https://alpha.com/blog'),
      Entry.new('Beta',  'https://beta.com/blog')
    ]
    assert_empty BlogValidator.validate(entries)
  end

  # -- report formatting ---------------------------------------------

  def test_format_report_no_issues
    assert_equal 'No validation issues found.', BlogValidator.format_report([])
  end

  def test_format_report_lists_each_kind
    entries = [
      Entry.new(nil,    'https://example.com/blog'),
      Entry.new('Beta', 'ftp://beta.com/blog'),
      Entry.new('Alpha', 'https://alpha.com/blog'),
      Entry.new('Alpha', 'https://gamma.com/blog')
    ]
    report = BlogValidator.format_report(BlogValidator.validate(entries))
    assert_match(/missing_name/, report)
    assert_match(/invalid_url/,  report)
    assert_match(/duplicate_name/, report)
  end

  # -- normalize_url -------------------------------------------------

  def test_normalize_url_is_nil_safe
    assert_nil BlogValidator.normalize_url(nil)
    assert_nil BlogValidator.normalize_url('')
    assert_nil BlogValidator.normalize_url('   ')
  end
end
