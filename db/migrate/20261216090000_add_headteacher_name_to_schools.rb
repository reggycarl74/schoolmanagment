class AddHeadteacherNameToSchools < ActiveRecord::Migration[8.0]
  def change
    add_column :schools, :headteacher_name, :string
  end
end
