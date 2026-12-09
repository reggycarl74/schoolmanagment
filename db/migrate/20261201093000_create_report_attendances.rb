class CreateReportAttendances < ActiveRecord::Migration[8.0]
  def change
    create_table :report_attendances do |t|
      t.references :student, null: false, foreign_key: true
      t.references :term, null: false, foreign_key: true
      t.integer :days_present, null: false
      t.integer :days_possible, null: false
      t.timestamps
    end
    add_index :report_attendances, [ :student_id, :term_id ], unique: true
  end
end
