#!/usr/bin/env ruby

require 'minitest/autorun'
require_relative '../lib/blog_validator'

# Tests for the Blog Validation & Quality Check system. Uses minitest, which
# ships with Ruby, so no new dependency is introduced.
class BlogValidatorTest < Minitest::Test
  def entry(name, web_url)
    { name: name, web_url: web_url }
  end

  # --- happy path ---------------------------------------------------------

  def test_valid_dataset_has_no_errors
    result = BlogValidator.validate([
                                      entry('Airbnb', 'https://medium.com/airbnb-engineering'),
                                      entry('Algolia', 'https://blog.algolia.com/')
                                    ])

    assert result.valid?
    assert_empty result.errors
    assert_empty result.warnings
    assert_equal 2, result.entry_count
  end

  # --- missing name -------------------------------------------------------

  def test_missing_name_is_an_error
    result = BlogValidator.validate([entry('', 'https://example.com/')])

    refute result.valid?
    assert_equal 1, result.errors.count
    assert_equal :missing_name, result.errors.first.type
  end

  def test_nil_name_is_an_error
    result = BlogValidator.validate([entry(nil, 'https://example.com/')])

    refute result.valid?
    assert(result.errors.any? { |i| i.type == :missing_name })
  end

  def test_whitespace_only_name_is_an_error
    result = BlogValidator.validate([entry('   ', 'https://example.com/')])

    assert(result.errors.any? { |i| i.type == :missing_name })
  end

  # --- missing url --------------------------------------------------------

  def test_missing_url_is_an_error
    result = BlogValidator.validate([entry('NoUrl', '')])

    refute result.valid?
    assert(result.errors.any? { |i| i.type == :missing_url })
  end

  def test_nil_url_is_an_error
    result = BlogValidator.validate([entry('NoUrl', nil)])

    assert(result.errors.any? { |i| i.type == :missing_url })
  end

  # --- invalid url --------------------------------------------------------

  def test_invalid_url_is_reported
    result = BlogValidator.validate([entry('BadUrl', 'not-a-url')])

    refute result.valid?
    assert(result.errors.any? { |i| i.type == :invalid_url })
  end

  def test_non_http_scheme_is_invalid
    result = BlogValidator.validate([entry('Ftp', 'ftp://example.com/feed')])

    assert(result.errors.any? { |i| i.type == :invalid_url })
  end

  def test_url_without_host_is_invalid
    result = BlogValidator.validate([entry('NoHost', 'http://')])

    assert(result.errors.any? { |i| i.type == :invalid_url })
  end

  def test_valid_url_with_query_and_subdomain_passes
    result = BlogValidator.validate([
                                      entry('Sub', 'https://tech.sub.example.com/blog?page=2&sort=new')
                                    ])

    assert result.valid?
  end

  # --- duplicate urls -----------------------------------------------------

  def test_exact_duplicate_urls_are_warned
    result = BlogValidator.validate([
                                      entry('A', 'https://example.com/blog'),
                                      entry('B', 'https://example.com/blog')
                                    ])

    assert result.valid?, 'duplicates are warnings, not errors'
    dup = result.warnings.select { |i| i.type == :duplicate_url }
    assert_equal 2, dup.count
  end

  def test_duplicate_urls_detected_after_normalization
    result = BlogValidator.validate([
                                      entry('A', 'https://example.com/blog'),
                                      entry('B', 'http://www.example.com/blog/')
                                    ])

    assert(result.warnings.any? { |i| i.type == :duplicate_url })
  end

  def test_distinct_urls_are_not_flagged
    result = BlogValidator.validate([
                                      entry('A', 'https://example.com/blog'),
                                      entry('B', 'https://example.com/other')
                                    ])

    assert_empty result.warnings
  end

  # --- duplicate names ----------------------------------------------------

  def test_duplicate_names_are_warned_case_insensitively
    result = BlogValidator.validate([
                                      entry('Acme', 'https://acme.com/'),
                                      entry('ACME', 'https://acme.io/')
                                    ])

    dup = result.warnings.select { |i| i.type == :duplicate_name }
    assert_equal 2, dup.count
  end

  # --- struct compatibility ----------------------------------------------

  def test_accepts_objects_responding_to_name_and_web_url
    struct = Struct.new(:name, :web_url)
    result = BlogValidator.validate([struct.new('Airbnb', 'https://medium.com/airbnb-engineering')])

    assert result.valid?
    assert_equal 1, result.entry_count
  end

  # --- report -------------------------------------------------------------

  def test_report_mentions_counts
    result = BlogValidator.validate([
                                      entry('', 'https://example.com/'),
                                      entry('Good', 'https://good.com/')
                                    ])
    report = result.report

    assert_includes report, 'Blog Validation & Quality Check'
    assert_includes report, 'Checked 2 blog entries.'
    assert_includes report, 'ERROR'
  end

  def test_empty_dataset_is_valid
    result = BlogValidator.validate([])

    assert result.valid?
    assert_equal 0, result.entry_count
  end
end
