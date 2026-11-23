class AllowUnknownAcademicYearDates < ActiveRecord::Migration[8.0]
  def change
    change_column_null :academic_years, :starts_on, true
    change_column_null :academic_years, :ends_on, true
  end
end
