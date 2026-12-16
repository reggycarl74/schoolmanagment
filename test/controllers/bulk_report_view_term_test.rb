require "test_helper"

class BulkReportViewTermTest < ActionDispatch::IntegrationTest
  test "admin locks and unlocks all classes without changing result entry" do
    sign_in(users(:admin))
    term = terms(:first)
    classrooms(:assigned).update!(result_entry_term: term)
    get assessment_settings_path
    assert_select "form[action=?]", apply_report_view_term_assessment_settings_path
    post apply_report_view_term_assessment_settings_path, params: { report_view_selection: "term:#{term.id}" }
    assert_redirected_to assessment_settings_path
    assert_equal [ term.id ], term.academic_year.classrooms.distinct.pluck(:report_view_term_id)
    assert_equal term.id, classrooms(:assigned).reload.result_entry_term_id
    post apply_report_view_term_assessment_settings_path, params: { report_view_selection: "year:#{term.academic_year_id}" }
    assert_equal [ nil ], term.academic_year.classrooms.distinct.pluck(:report_view_term_id)
  end

  test "teacher cannot apply a bulk lock" do
    sign_in(users(:teacher_user))
    post apply_report_view_term_assessment_settings_path, params: { report_view_selection: "term:#{terms(:first).id}" }
    assert_redirected_to root_path
    assert_nil classrooms(:assigned).reload.report_view_term_id
  end

  test "admin cannot choose another schools year" do
    school = School.create!(name: "Other", code: "OTHER")
    year = school.academic_years.create!(name: "2026-2027")
    sign_in(users(:admin))
    post apply_report_view_term_assessment_settings_path, params: { report_view_selection: "year:#{year.id}" }
    assert_response :not_found
    assert_nil classrooms(:assigned).reload.report_view_term_id
  end

  private

  def sign_in(user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end
end
