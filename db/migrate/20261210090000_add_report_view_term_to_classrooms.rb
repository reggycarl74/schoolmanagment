class AddReportViewTermToClassrooms < ActiveRecord::Migration[8.0]
  def change
    add_reference :classrooms, :report_view_term, foreign_key: { to_table: :terms }
  end
end
