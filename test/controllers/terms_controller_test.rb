require "test_helper"

class TermsControllerTest < ActionDispatch::IntegrationTest
  setup do
    user = users(:admin)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
  end

  test "settings renders term controls and admin can create edit and delete an unused term" do
    get school_setting_path
    assert_response :success
    assert_select 'input[type=submit][value="Add report term"]'
    assert_difference "Term.count", 1 do
      post terms_path, params: { term: { academic_year_id: academic_years(:current).id, name: "Term 2", position: 2 } }
    end
    assert_redirected_to school_setting_path
    term = Term.find_by!(academic_year: academic_years(:current), position: 2)
    assert_nil term.starts_on
    get edit_term_path(term)
    assert_response :success
    patch term_path(term), params: { term: { name: "Second term", starts_on: "2027-01-01", ends_on: "2027-04-01" } }
    assert_redirected_to school_setting_path
    assert_equal "Second term", term.reload.name
    assert_equal Date.new(2027, 1, 1), term.starts_on
    assert_difference "Term.count", -1 do
      delete term_path(term)
    end
  end

  test "invalid term keeps entered values and reports errors" do
    assert_no_difference "Term.count" do
      post terms_path, params: { term: { academic_year_id: academic_years(:current).id, name: "Duplicate order", position: 1 } }
    end
    assert_response :unprocessable_entity
    assert_select 'input[value="Duplicate order"]'
    assert_select "[role=alert]", text: /Position has already been taken/
  end

  test "cannot delete a term used by courses" do
    assert_no_difference "Term.count" do
      delete term_path(terms(:first))
    end
    assert_redirected_to school_setting_path
    assert_match /cannot be deleted/, flash[:alert]
  end

  test "cannot delete a term selected for class result entry" do
    term = academic_years(:current).terms.create!(name: "Term 2", position: 2)
    classrooms(:assigned).update!(result_entry_term: term)
    assert_no_difference "Term.count" do
      delete term_path(term)
    end
    assert_match /cannot be deleted/, flash[:alert]
  end

  test "deleting a term preserves report comments" do
    term = academic_years(:current).terms.create!(name: "Term 2", position: 2)
    comment = term.report_card_comments.create!(student: students(:visible), author: users(:admin), kind: :administrator, body: "Keep this report comment")
    assert_no_difference [ "Term.count", "ReportCardComment.count" ] do
      delete term_path(term)
    end
    assert_redirected_to school_setting_path
    assert_match /cannot be deleted/, flash[:alert]
    assert_equal "Keep this report comment", comment.reload.body
  end

  test "invalid date edits do not change the term" do
    term = terms(:first)
    original = term.starts_on
    patch term_path(term), params: { term: { starts_on: "2028-01-01", ends_on: "2028-02-01" } }
    assert_response :unprocessable_entity
    assert_equal original, term.reload.starts_on
    patch term_path(term), params: { term: { position: 0 } }
    assert_response :unprocessable_entity
    assert_equal 1, term.reload.position
  end

  test "teacher cannot manage terms" do
    delete session_path
    user = users(:teacher_user)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    get edit_term_path(terms(:first))
    assert_redirected_to root_path
    post terms_path, params: { term: { academic_year_id: academic_years(:current).id, name: "Term 2", position: 2 } }
    assert_redirected_to root_path
    patch term_path(terms(:first)), params: { term: { name: "Changed" } }
    assert_redirected_to root_path
    delete term_path(terms(:first))
    assert_redirected_to root_path
    assert_equal "Term 1", terms(:first).reload.name
  end

  test "other schools terms cannot be managed" do
    school = School.create!(name: "Other", code: "OTHER")
    year = school.academic_years.create!(name: "2026-2027")
    term = year.terms.create!(name: "Private", position: 1)
    get edit_term_path(term)
    assert_response :not_found
    patch term_path(term), params: { term: { name: "Changed" } }
    assert_response :not_found
    delete term_path(term)
    assert_response :not_found
    post terms_path, params: { term: { academic_year_id: year.id, name: "Term 2", position: 2 } }
    assert_response :not_found
    assert_equal "Private", term.reload.name
  end
end
