class AllowUnknownStudentAdmissionAndEnrollmentDates < ActiveRecord::Migration[8.0]
  def change
    change_column_null :students, :admitted_on, true
    change_column_null :enrollments, :enrolled_on, true
  end
end
