require "test_helper"
require "stringio"

class StudentCsvImportTest < ActiveSupport::TestCase
  self.fixture_table_names = %w[schools academic_years grade_levels classrooms students enrollments users]

  test "creates and enrolls students and repeat uploads do not duplicate them" do
    assert_difference [ "Student.count", "Enrollment.count" ], 1 do
      assert_equal 1, import(csv)
    end
    assert_no_difference [ "Student.count", "Enrollment.count" ] do
      import(csv)
    end
    student = schools(:demo).students.find_by!(admission_number: "00123")
    assert_equal classrooms(:assigned), student.enrollments.first.classroom
    assert_equal Date.new(2026, 8, 1), student.enrollments.first.enrolled_on
  end

  test "invalid later row rolls back students and enrollments" do
    content = csv + "00234,Bad,Date,2015-02-30,male,2026-08-01\n"
    assert_no_difference [ "Student.count", "Enrollment.count" ] do
      error = assert_raises(StudentCsvImport::Error) { import(content) }
      assert_match "Row 3", error.message
    end
  end

  test "existing student details update without changing enrollment" do
    content = csv.sub("00123", "V001").sub("Jane", "Updated")
    assert_no_difference [ "Student.count", "Enrollment.count" ] do
      import(content)
    end
    assert_equal "Updated", students(:visible).reload.first_name
  end

  test "another class in same year is rejected" do
    error = assert_raises(StudentCsvImport::Error) { import(csv.sub("00123", "H001")) }
    assert_match "already enrolled", error.message
    assert_equal "Hidden", students(:hidden).reload.first_name
  end

  test "rejects missing headers duplicate admissions and invalid enums" do
    [ "first_name\nJane\n", csv + csv.lines.last, csv.sub("female", "invalid") ].each do |content|
      assert_no_difference [ "Student.count", "Enrollment.count" ] do
        assert_raises(StudentCsvImport::Error) { import(content) }
      end
    end
  end

  test "accepts UTF-8 BOM and optional enrollment date" do
    content = "\uFEFF" + csv.lines.first.strip + ",enrolled_on\n" + csv.lines.last.strip + ",2026-09-01\n"
    import(content)
    assert_equal Date.new(2026, 9, 1), Student.find_by!(admission_number: "00123").enrollments.first.enrolled_on
  end

  test "rejects empty missing oversized and malformed files" do
    [ "", StudentCsvImport.template, '"unterminated', "x" * (StudentCsvImport::MAX_BYTES + 1) ].each do |content|
      assert_raises(StudentCsvImport::Error) { import(content) }
    end
    assert_raises(StudentCsvImport::Error) do
      StudentCsvImport.new(school: schools(:demo), classroom: classrooms(:assigned), file: nil).call
    end
  end

  test "rejects classes from another school" do
    classroom = classrooms(:assigned)
    classroom.school_id = -1
    assert_raises(StudentCsvImport::Error) do
      StudentCsvImport.new(school: schools(:demo), classroom:, file: StringIO.new(csv)).call
    end
  end

  test "places every student in the class named in the class column" do
    content = "admission_number,first_name,last_name,date_of_birth,gender,admitted_on,class\n" \
      "A1,Ama,Mensah,2015-01-01,female,2026-08-01,Grade 4A\n" \
      "A2,Kofi,Owusu,2015-02-01,male,2026-08-01,grade 4b\n" \
      "A3,Esi,Boateng,2015-03-01,female,2026-08-01,  Grade 4B \n"
    importer = StudentCsvImport.new(school: schools(:demo), file: StringIO.new(content))
    assert_difference [ "Student.count", "Enrollment.count" ], 3 do
      assert_equal 3, importer.call
    end
    assert_equal({ "Grade 4A" => 1, "Grade 4B" => 2 }, importer.counts_by_class)
    assert_equal classrooms(:unassigned), Student.find_by!(admission_number: "A2").enrollments.first.classroom
    assert_equal classrooms(:assigned), Student.find_by!(admission_number: "A1").enrollments.first.classroom
  end

  test "blank class uses the default class and unknown class rolls back everything" do
    content = "admission_number,first_name,last_name,date_of_birth,gender,admitted_on,class\nA1,Ama,Mensah,2015-01-01,female,2026-08-01,\n"
    import(content)
    assert_equal classrooms(:assigned), Student.find_by!(admission_number: "A1").enrollments.first.classroom

    bad = content.sub("A1", "A9") + "A8,Kofi,Owusu,2015-02-01,male,2026-08-01,Grade 9Z\n"
    assert_no_difference [ "Student.count", "Enrollment.count" ] do
      error = assert_raises(StudentCsvImport::Error) { import(bad) }
      assert_match "Row 3: Class \"Grade 9Z\" does not exist", error.message
    end
  end

  test "requires a class column or a default class" do
    error = assert_raises(StudentCsvImport::Error) do
      StudentCsvImport.new(school: schools(:demo), file: StringIO.new(csv)).call
    end
    assert_match "class or grade column", error.message

    blank_class = csv.lines.first.strip + ",class\n" + csv.lines.last.strip + ",\n"
    error = assert_raises(StudentCsvImport::Error) do
      StudentCsvImport.new(school: schools(:demo), file: StringIO.new(blank_class)).call
    end
    assert_match "class or grade is required", error.message
  end

  test "imports rows with blank optional fields and keeps existing details" do
    content = "admission_number,first_name,last_name,date_of_birth,gender,admitted_on,class\n" \
      "B1,Abena,Asante,,,,Grade 4A\n" \
      "V001,,,,,,\n"
    travel_to Date.new(2026, 9, 15) do
      assert_difference [ "Student.count", "Enrollment.count" ], 1 do
        StudentCsvImport.new(school: schools(:demo), classroom: classrooms(:assigned), file: StringIO.new(content)).call
      end
    end
    student = Student.find_by!(admission_number: "B1")
    assert_nil student.date_of_birth
    assert_equal "undisclosed", student.gender
    assert_equal Date.new(2026, 9, 15), student.admitted_on
    assert_equal "Visible", students(:visible).reload.first_name
    assert_not_nil students(:visible).date_of_birth
  end

  test "accepts a file with only admission number, names, and class" do
    content = "admission_number,first_name,last_name,class\nC1,Yaw,Darko,Grade 4B\n"
    assert_equal 1, StudentCsvImport.new(school: schools(:demo), file: StringIO.new(content)).call
    assert_equal classrooms(:unassigned), Student.find_by!(admission_number: "C1").enrollments.first.classroom
  end

  test "grade selects its only class in the academic year" do
    classrooms(:unassigned).update!(academic_year: schools(:demo).academic_years.create!(name: "Other year", starts_on: "2025-08-01", ends_on: "2026-07-31"))
    content = "admission_number,first_name,last_name,grade\nG1,Ama,Mensah,grade 4\n"
    assert_equal 1, StudentCsvImport.new(school: schools(:demo), file: StringIO.new(content)).call
    assert_equal classrooms(:assigned), Student.find_by!(admission_number: "G1").enrollments.first.classroom
  end

  test "ambiguous grade requires a class and matching default resolves it" do
    content = "admission_number,first_name,last_name,grade\nG2,Ama,Mensah,Grade 4\n"
    error = assert_raises(StudentCsvImport::Error) do
      StudentCsvImport.new(school: schools(:demo), file: StringIO.new(content)).call
    end
    assert_match "multiple classes", error.message
    assert_equal 1, import(content)
  end

  test "grade must match the explicit class" do
    content = "admission_number,first_name,last_name,class,grade\nG3,Ama,Mensah,Grade 4A,Grade 5\n"
    error = assert_raises(StudentCsvImport::Error) { import(content) }
    assert_match "does not match", error.message
    assert_not Student.exists?(admission_number: "G3")
  end

  test "generates unique admission numbers when the column is omitted" do
    content = "first_name,last_name,class\nAma,Mensah,Grade 4A\nKofi,Owusu,Grade 4B\n"
    assert_difference [ "Student.count", "Enrollment.count" ], 2 do
      StudentCsvImport.new(school: schools(:demo), file: StringIO.new(content)).call
    end
    students = schools(:demo).students.where(first_name: %w[Ama Kofi]).to_a
    assert_equal 2, students.map(&:admission_number).uniq.size
    students.each { |student| assert_match(/\ASTU-[0-9A-F]{16}\z/, student.admission_number) }
  end

  test "mixes generated numbers and existing student updates" do
    content = "admission_number,first_name,last_name\n,Ama,Mensah\nV001,Updated,Student\n"
    assert_difference [ "Student.count", "Enrollment.count" ], 1 do
      import(content)
    end
    assert_equal "Updated", students(:visible).reload.first_name
    assert_equal "V001", students(:visible).admission_number
  end

  test "rolls back generated students when a later row is invalid" do
    content = "first_name,last_name,class\nAma,Mensah,Grade 4A\nKofi,Owusu,Missing class\n"
    assert_no_difference [ "Student.count", "Enrollment.count" ] do
      assert_raises(StudentCsvImport::Error) do
        StudentCsvImport.new(school: schools(:demo), file: StringIO.new(content)).call
      end
    end
  end

  private

  def import(content)
    StudentCsvImport.new(school: schools(:demo), classroom: classrooms(:assigned), file: StringIO.new(content)).call
  end

  def csv
    "admission_number,first_name,last_name,date_of_birth,gender,admitted_on\n00123,Jane,Smith,2015-02-01,female,2026-08-01\n"
  end
end
