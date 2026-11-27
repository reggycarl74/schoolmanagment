require "test_helper"

class SubjectManagementTest < ActionDispatch::IntegrationTest
  setup do
    sign_in(users(:admin))
    @subject = schools(:demo).subjects.create!(name: "New subject", code: "NEW")
  end

  test "admin edits and deletes an unused subject" do
    get subjects_path
    assert_select "a[href=?]", edit_subject_path(@subject)
    get edit_subject_path(@subject)
    assert_response :success
    patch subject_path(@subject), params: { subject: { name: "Music", code: "MUS", position: 3 } }
    assert_redirected_to subjects_path
    assert_equal "Music", @subject.reload.name
    assert_equal 3, @subject.position
    assert_difference "Subject.count", -1 do
      delete subject_path(@subject)
    end
  end

  test "invalid edits preserve existing values" do
    patch subject_path(@subject), params: { subject: { code: subjects(:math).code, position: 0 } }
    assert_response :unprocessable_entity
    assert_equal "NEW", @subject.reload.code
  end

  test "used subjects and their dependent records are preserved" do
    assert_no_difference [ "Subject.count", "CourseSection.count", "TeachingAssignment.count" ] do
      delete subject_path(subjects(:math))
    end
    assert_redirected_to subjects_path
    assert_match /cannot be deleted/, flash[:alert]
  end

  test "other schools subjects cannot be changed" do
    school = School.create!(name: "Other", code: "OTHER")
    subject = school.subjects.create!(name: "Other", code: "OTHER")
    get edit_subject_path(subject)
    assert_response :not_found
    patch subject_path(subject), params: { subject: { name: "Changed" } }
    assert_response :not_found
    delete subject_path(subject)
    assert_response :not_found
  end

  test "teachers cannot change subjects" do
    delete session_path
    sign_in(users(:teacher_user))
    get subjects_path
    assert_select "a[href=?]", edit_subject_path(@subject), count: 0
    get edit_subject_path(@subject)
    assert_redirected_to root_path
    patch subject_path(@subject), params: { subject: { name: "Changed" } }
    assert_redirected_to root_path
    delete subject_path(@subject)
    assert_redirected_to root_path
    assert_equal "New subject", @subject.reload.name
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
