require "test_helper"

class UndatedReportTermsTest < ActionDispatch::IntegrationTest
  test "report selector displays all three undated terms" do
    year = academic_years(:current)
    year.update!(starts_on: nil, ends_on: nil)
    terms(:first).update!(starts_on: nil, ends_on: nil)
    [2, 3].each { |position| year.terms.create!(name: "Term #{position}", position: position) }
    user = users(:admin)
    post session_path, params: { session: { school_code: user.school.code, email: user.email, password: "Password123!" } }
    get report_card_path(students(:visible)), params: { term_id: terms(:first).id }
    assert_response :success
    [1, 2, 3].each do |position|
      assert_select "select[name=term_id] option", text: "#{year.name} · Term #{position}"
    end
  end
end
