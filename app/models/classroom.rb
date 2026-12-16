class Classroom < ApplicationRecord
  enum :report_template, { classic: 0, jhs_detailed: 1, compact_summary: 2 }, default: :classic

  belongs_to :school
  belongs_to :academic_year
  belongs_to :grade_level
  belongs_to :homeroom_teacher, class_name: "Teacher", optional: true, inverse_of: :homeroom_classrooms
  belongs_to :report_view_term, class_name: "Term", optional: true
  belongs_to :result_entry_term, class_name: "Term", optional: true
  has_many :enrollments, dependent: :restrict_with_error
  has_many :students, through: :enrollments
  has_many :course_sections, dependent: :destroy
  has_many :teaching_assignments, dependent: :destroy
  has_many :teachers, through: :teaching_assignments
  has_many :class_subject_orders, dependent: :destroy
  has_many :grading_scales, dependent: :destroy

  validates :name, presence: true, uniqueness: { scope: :academic_year_id }
  validates :capacity, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :report_template, presence: true
  validate :report_view_term_matches_year

  private

  def report_view_term_matches_year
    if report_view_term && report_view_term.academic_year_id != academic_year_id
      errors.add(:report_view_term, "must belong to the class academic year")
    end
  end
end
