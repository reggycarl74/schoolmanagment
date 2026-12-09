class AllowUnknownAssessmentDueDates < ActiveRecord::Migration[8.0]
  def change
    change_column_null :assessments, :due_on, true
  end
end
