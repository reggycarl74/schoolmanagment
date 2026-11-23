require "test_helper"

class GradeBandEditsTest < ActionDispatch::IntegrationTest
  setup do
    @school = schools(:demo)
    @scale = @school.grading_scales.create!(letter: "A", minimum_percentage: 80, remark: "Excellent")
    sign_in(users(:admin))
  end

  test "admin edits existing default band without creating a duplicate" do
    get assessment_settings_path
    assert_select "a[href=?]", edit_assessment_setting_grade_band_path(@scale)
    get edit_assessment_setting_grade_band_path(@scale)
    assert_response :success
    assert_select 'input[name="grading_scale[letter]"][value=A]'
    assert_no_difference "GradingScale.count" do
      patch assessment_setting_grade_band_path(@scale), params: { grading_scale: { letter: "A+", minimum_percentage: 85.5, remark: "Outstanding" } }
    end
    assert_redirected_to assessment_settings_path
    assert_equal [ "A+", 85.5, "Outstanding" ], @scale.reload.attributes.values_at("letter", "minimum_percentage", "remark")
  end

  test "class band stays in its original class" do
    @scale.update!(classroom: classrooms(:assigned))
    patch assessment_setting_grade_band_path(@scale), params: { grading_scale: { letter: "B", classroom_id: classrooms(:unassigned).id, school_id: 0 } }
    assert_redirected_to assessment_settings_path(classroom_id: classrooms(:assigned).id)
    assert_equal classrooms(:assigned).id, @scale.reload.classroom_id
    assert_equal @school.id, @scale.school_id
  end

  test "invalid threshold and duplicate grade preserve saved values" do
    patch assessment_setting_grade_band_path(@scale), params: { grading_scale: { minimum_percentage: 101 } }
    assert_response :unprocessable_entity
    assert_select "[role=alert]"
    assert_equal 80, @scale.reload.minimum_percentage
    @school.grading_scales.create!(letter: "B", minimum_percentage: 60)
    patch assessment_setting_grade_band_path(@scale), params: { grading_scale: { letter: "B" } }
    assert_response :unprocessable_entity
    assert_equal "A", @scale.reload.letter
  end

  test "teacher cannot edit bands" do
    delete session_path
    sign_in(users(:teacher_user))
    get edit_assessment_setting_grade_band_path(@scale)
    assert_redirected_to root_path
    patch assessment_setting_grade_band_path(@scale), params: { grading_scale: { letter: "Changed" } }
    assert_redirected_to root_path
    assert_equal "A", @scale.reload.letter
  end

  test "admin cannot edit another schools band" do
    school = School.create!(name: "Other", code: "OTHER")
    scale = school.grading_scales.create!(letter: "A", minimum_percentage: 80)
    get edit_assessment_setting_grade_band_path(scale)
    assert_response :not_found
    patch assessment_setting_grade_band_path(scale), params: { grading_scale: { letter: "Changed" } }
    assert_response :not_found
    assert_equal "A", scale.reload.letter
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
