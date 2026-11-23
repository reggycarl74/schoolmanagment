require "test_helper"

class TermTest < ActiveSupport::TestCase
  test "undated report terms persist and sort by academic year and position" do
    year = academic_years(:current)
    year.update!(starts_on: nil, ends_on: nil)
    first = terms(:first)
    first.update!(starts_on: nil, ends_on: nil)
    second = year.terms.create!(name: "Term 2", position: 2)
    third = year.terms.create!(name: "Term 3", position: 3)
    assert_equal [first, second, third], [third, first, second].sort_by(&:chronological_key)
    assert_not second.reload.dates_configured?
    second.assign_attributes(starts_on: Date.new(2027, 1, 1), ends_on: Date.new(2027, 4, 1))
    assert_not second.valid?
  end
end
