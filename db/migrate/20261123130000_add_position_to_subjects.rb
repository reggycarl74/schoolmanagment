class AddPositionToSubjects < ActiveRecord::Migration[8.0]
  def change
    add_column :subjects, :position, :integer
    add_index :subjects, [ :school_id, :position ]
  end
end
