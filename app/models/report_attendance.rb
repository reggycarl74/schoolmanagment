class ReportAttendance < ApplicationRecord
  belongs_to :student
  belongs_to :term

  validates :term_id, uniqueness: { scope: :student_id }
  validates :days_present, :days_possible, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :days_present, numericality: { less_than_or_equal_to: :days_possible }, if: -> { days_possible.present? && days_present.present? }
end
