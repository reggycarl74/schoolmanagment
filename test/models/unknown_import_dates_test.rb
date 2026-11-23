require "test_helper"

class UnknownImportDatesTest < ActiveSupport::TestCase
  test "imported students enrollments and academic years can persist unknown dates" do
    year = academic_years(:current)
    year.update!(starts_on: nil, ends_on: nil)
    assert_nil year.reload.starts_on
    assert_nil year.ends_on

    student = Student.first!
    student.update!(admitted_on: nil)
    assert_nil student.reload.admitted_on

    enrollment = Enrollment.first!
    enrollment.update!(enrolled_on: nil)
    assert_nil enrollment.reload.enrolled_on
  end

  test "daily fees do not charge before the academic calendar is configured" do
    year = academic_years(:current)
    year.update!(starts_on: nil, ends_on: nil)
    fee = FeeStructure.new(academic_year: year, active: true, frequency: :daily, starts_on: Date.new(2026, 8, 1))
    assert_equal false, fee.chargeable_on?(Date.new(2026, 11, 23))
  end
end
