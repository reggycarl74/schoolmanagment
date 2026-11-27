require "test_helper"

class ClassAssessmentSettingsCopyTest < ActiveSupport::TestCase
  test "copies bands independently and repeat copies do not duplicate" do
    school = schools(:demo)
    source = classrooms(:assigned)
    target = classrooms(:unassigned)
    original = school.grading_scales.create!(classroom: source, letter: "A", minimum_percentage: 80, remark: "Great")
    2.times { ClassAssessmentSettingsCopy.call(school: school, source: source, target: target, selection: "both") }
    assert_equal 1, school.grading_scales.where(classroom: target).count
    assert_equal 5, school.assessment_components.where(classroom: target).count
    school.grading_scales.find_by!(classroom: target).update!(remark: "Changed")
    assert_equal "Great", original.reload.remark
  end

  test "missing grade bands rolls back component replacement" do
    school = schools(:demo)
    source = classrooms(:assigned)
    target = classrooms(:unassigned)
    old = school.assessment_components.create!(classroom: target, title: "Original", position: 1, maximum_points: 10, kind: :quiz)
    assert_raises(ClassAssessmentSettingsCopy::Error) { ClassAssessmentSettingsCopy.call(school: school, source: source, target: target, selection: "both") }
    assert_equal "Original", old.reload.title
    assert_equal 1, school.assessment_components.where(classroom: target).count
  end
end
