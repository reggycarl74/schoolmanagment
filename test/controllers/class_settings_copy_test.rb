require "test_helper"

class ClassSettingsCopyTest < ActionDispatch::IntegrationTest
  test "administrator can copy columns and see the class selector" do
    sign_in(users(:admin))
    get assessment_settings_path(classroom_id: classrooms(:assigned).id)
    assert_response :success
    assert_select "select[name=source_classroom_id]"
    post copy_from_class_assessment_settings_path, params: { classroom_id: classrooms(:unassigned).id, source_classroom_id: classrooms(:assigned).id, selection: "components" }
    assert_redirected_to assessment_settings_path(classroom_id: classrooms(:unassigned).id)
    assert_equal 5, schools(:demo).assessment_components.where(classroom: classrooms(:unassigned)).count
  end

  test "teacher cannot copy settings" do
    sign_in(users(:teacher_user))
    assert_no_difference "AssessmentComponent.count" do
      post copy_from_class_assessment_settings_path, params: { classroom_id: classrooms(:unassigned).id, source_classroom_id: classrooms(:assigned).id, selection: "components" }
    end
    assert_redirected_to root_path
  end

  test "other school classes are inaccessible" do
    sign_in(users(:admin))
    school = School.create!(name: "Other", code: "OTHER")
    year = school.academic_years.create!(name: "2026-2027")
    grade = school.grade_levels.create!(name: "One", position: 1)
    other = school.classrooms.create!(name: "Other", academic_year: year, grade_level: grade)
    [ [ other.id, classrooms(:assigned).id ], [ classrooms(:assigned).id, other.id ] ].each do |target, source|
      post copy_from_class_assessment_settings_path, params: { classroom_id: target, source_classroom_id: source, selection: "components" }
      assert_response :not_found
    end
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
