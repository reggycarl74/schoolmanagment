class AllowUnknownTermDates < ActiveRecord::Migration[8.0]
  def change
    change_column_null :terms, :starts_on, true
    change_column_null :terms, :ends_on, true
  end
end
