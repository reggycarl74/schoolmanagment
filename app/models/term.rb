class Term < ApplicationRecord
  belongs_to :academic_year
  has_many :course_sections, dependent: :restrict_with_error
  has_many :report_attendances, dependent: :restrict_with_error
  has_many :report_card_comments, dependent: :restrict_with_error
  has_many :report_view_classrooms, class_name: "Classroom", foreign_key: :report_view_term_id, dependent: :restrict_with_error
  has_many :result_entry_classrooms, class_name: "Classroom", foreign_key: :result_entry_term_id, dependent: :restrict_with_error

  validates :name, :position, presence: true
  validates :position, uniqueness: { scope: :academic_year_id }
  validates :position, numericality: { only_integer: true, greater_than: 0 }
  validate :dates_within_academic_year

  def dates_configured? = starts_on.present? && ends_on.present?

  def chronological_key
    [ academic_year.starts_on || Date.new(academic_year.name.to_i, 1, 1), position, id || 0 ]
  end

  private

  def dates_within_academic_year
    if starts_on.present? != ends_on.present?
      errors.add(:base, "Enter both term dates or leave both blank")
      return
    end
    return unless academic_year && starts_on && ends_on
    unless academic_year.starts_on && academic_year.ends_on
      errors.add(:base, "Set academic-year dates before term dates")
      return
    end
    return if starts_on >= academic_year.starts_on && ends_on <= academic_year.ends_on && ends_on > starts_on

    errors.add(:base, "term dates must be ordered and inside the academic year")
  end
end
