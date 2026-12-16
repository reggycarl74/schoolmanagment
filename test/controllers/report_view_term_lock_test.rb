require "test_helper"

class ReportViewTermLockTest < ActionDispatch::IntegrationTest
  setup do
    @classroom = classrooms(:assigned)
    @student = students(:visible)
    @term = terms(:first)
    @second = @term.academic_year.terms.create!(name: "Term 2", position: 2)
  end

  test "admin locks reports separately from result entry and can still view all terms" do
    sign_in(users(:admin))
    post assessment_settings_path, params: { setting_type: "classroom", classroom_id: @classroom.id, result_entry_term_id: @second.id, report_view_term_id: @term.id }
    assert_redirected_to assessment_settings_path(classroom_id: @classroom.id)
    assert_equal @term.id, @classroom.reload.report_view_term_id
    assert_equal @second.id, @classroom.result_entry_term_id
    get report_card_path(@student, term_id: @second.id)
    assert_response :success
    assert_select "select[name=term_id] option", count: 2
    post assessment_settings_path, params: { setting_type: "classroom", classroom_id: @classroom.id, report_view_term_id: "" }
    assert_nil @classroom.reload.report_view_term_id
  end

  test "teacher can only view locked term even using a direct link" do
    @classroom.update!(report_view_term: @term)
    sign_in(users(:teacher_user))
    get report_card_path(@student)
    assert_response :success
    assert_select "select[name=term_id] option", count: 1
    assert_select "select[name=term_id] option[value=?]", @term.id.to_s
    get report_card_path(@student, term_id: @second.id)
    assert_redirected_to report_card_path(@student)
    assert_match /locked/, flash[:alert]
    assert_no_difference "ReportAttendance.count" do
      patch attendance_report_card_path(@student, term_id: @second.id), params: { report_attendance: { days_present: 5, days_possible: 10 } }
    end
    assert_response :not_found
  end

  test "unlocked class offers all terms and teacher cannot change the lock" do
    sign_in(users(:teacher_user))
    get report_card_path(@student, term_id: @second.id)
    assert_response :success
    assert_select "select[name=term_id] option", count: 2
    post assessment_settings_path, params: { setting_type: "classroom", classroom_id: @classroom.id, report_view_term_id: @term.id }
    assert_redirected_to root_path
    assert_nil @classroom.reload.report_view_term_id
  end

  test "term from another academic year is rejected" do
    other = @term.academic_year.school.academic_years.create!(name: "2027-2028")
    term = other.terms.create!(name: "Other term", position: 1)
    sign_in(users(:admin))
    post assessment_settings_path, params: { setting_type: "classroom", classroom_id: @classroom.id, report_view_term_id: term.id }
    assert_response :not_found
    assert_nil @classroom.reload.report_view_term_id
  end

  test "admin report defaults to configured viewing term but can select another term" do
    @classroom.update!(report_view_term: @term, result_entry_term: @second)
    sign_in(users(:admin))
    get report_card_path(@student)
    assert_response :success
    assert_select "select[name=term_id] option[selected][value=?]", @term.id.to_s
    get report_card_path(@student, term_id: @second.id)
    assert_response :success
    assert_select "select[name=term_id] option[selected][value=?]", @second.id.to_s
    @classroom.update!(report_view_term: nil, result_entry_term: @term)
    get report_card_path(@student)
    assert_select "select[name=term_id] option[selected][value=?]", @term.id.to_s
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
