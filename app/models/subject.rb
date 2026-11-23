class Subject < ApplicationRecord
  belongs_to :school
  has_many :course_sections, dependent: :restrict_with_error
  has_many :class_subject_orders, dependent: :destroy
  has_many :teaching_assignments, dependent: :restrict_with_error

  validates :name, :code, presence: true
  validates :code, uniqueness: { scope: :school_id }
  validates :position, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  # School-wide report order; subjects without a position come last, alphabetically.
  scope :in_report_order, -> { order(Arel.sql("subjects.position IS NULL, subjects.position, subjects.name")) }

  before_create { self.position ||= (school.subjects.maximum(:position) || 0) + 1 }
end
