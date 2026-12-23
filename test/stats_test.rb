# frozen_string_literal: true

require "minitest/autorun"
require "yaml"
require "date"
require_relative "../lib/locations"
require_relative "../lib/stats"

class StatsTest < Minitest::Test
  LOCATIONS = Locations.new(
    "The Mutt" => { "location_ids" => [1], "ao_ids" => [10] },
    "Bayside" => { "location_ids" => [2], "ao_ids" => [20] },
    "GRC" => { "name_starts_with" => "GRC" }
  )
  EVENTS = [
    { "id" => 1, "orgId" => 10, "locationId" => 1, "name" => "Rooster" },
    { "id" => 2, "orgId" => 10, "locationId" => 1, "name" => "Rooster" },
    { "id" => 3, "orgId" => 20, "locationId" => 2, "name" => "Max" }
  ].freeze

  def record(user_id, type = "pax", name = "PAX #{user_id}")
    { "userId" => user_id, "attendanceType" => type, "user" => { "id" => user_id, "f3Name" => name } }
  end

  def attendance
    { 1 => [record(1, "q"), record(2)],
      2 => [record(1), record(1, "q"), record(2, "co_q")],
      3 => [record(1)] }
  end

  def stats(events = EVENTS, records = attendance, **options)
    Stats.new(events, records, locations: LOCATIONS, **options)
  end

  def test_counts_posts_and_qs_by_location
    first = stats.pax.first
    assert_equal [3, 2], [first.posts, first.qs]
    assert_equal({ "The Mutt" => 2, "Bayside" => 1 }, first.posts_at)
    assert_equal({ "The Mutt" => 2 }, first.qs_at)
  end

  def test_co_q_credit_is_optional
    assert_equal 1, stats.pax[1].qs
    assert_equal 0, stats(count_co_q: false).pax[1].qs
  end

  def test_accounts_with_the_same_name_are_one_person
    pax = stats(EVENTS.first(2), { 1 => [record(1, "pax", "Dauber")], 2 => [record(9, "pax", "dauber ")] }).pax
    assert_equal [["Dauber", 2]], pax.map { |p| [p.name, p.posts] }
  end

  def test_people_without_a_name_stay_separate
    pax = stats(EVENTS.first(1), { 1 => [record(1, "pax", nil), record(2).merge("user" => nil)] }).pax
    assert_equal ["Unnamed PAX", "Unnamed PAX"], pax.map(&:name)
  end

  def test_only_listed_pax_are_shown
    records = { 1 => [record(1, "q", "caitlin clark (C Squared)"), record(2, "pax", "Lights Out"), record(3, "pax", nil)] }
    pax = stats(EVENTS.first(1), records, only: ["Tron", "Caitlin Clark"]).pax
    assert_equal [["Caitlin Clark", 1, 1], ["Tron", 0, 0]], pax.map { |p| [p.name, p.posts, p.qs] }
  end

  def test_names_are_alphabetical
    pax = stats(EVENTS.first(1), { 1 => [record(1, "q", "Zed"), record(2, "pax", "apple")] }).pax
    assert_equal %w[apple Zed], pax.map(&:name)
  end

  def test_location_rules
    where = ->(event) { LOCATIONS.for(event) }
    assert_equal "GRC", where.call("name" => "GrC hills", "locationId" => 1, "orgId" => 10)
    assert_equal "Bayside", where.call("name" => "Run", "locationId" => 2, "orgId" => 10)
    assert_equal "The Mutt", where.call("name" => "Pre ruck", "locationId" => nil, "orgId" => 10)
    assert_equal "Other", where.call("name" => "Run", "locationId" => nil, "orgId" => 99)
    assert_equal "Other", where.call("name" => "Run", "locationId" => 99, "orgId" => 10)
    assert_equal ["Bayside", "GRC", "The Mutt", "Other"], LOCATIONS.names
  end

  def test_config_has_no_location_or_ao_listed_twice
    rules = YAML.safe_load(File.read(File.join(__dir__, "../challenge.yml"), encoding: "UTF-8"), permitted_classes: [Date])["locations"]
    %w[location_ids ao_ids].each do |key|
      ids = rules.values.flat_map { |rule| Array(rule[key]) }
      assert_equal ids.uniq, ids
    end
  end
end
