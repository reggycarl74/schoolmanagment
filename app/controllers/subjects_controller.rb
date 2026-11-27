class SubjectsController < ResourceIndexController
  before_action :require_administrator, only: %i[new create edit update destroy]
  before_action :set_subject, only: %i[edit update destroy]
  def index
    @records = current_school.subjects.in_report_order
  end

  def new
    @subject = current_school.subjects.new
  end

  def create
    @subject = current_school.subjects.new(subject_params)

    if @subject.save
      redirect_to subjects_path, notice: "Subject was added successfully."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit; end

  def update
    if @subject.update(subject_params)
      redirect_to subjects_path, notice: "Subject was updated successfully."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @subject.destroy
      redirect_to subjects_path, notice: "Subject was deleted."
    else
      redirect_to subjects_path, alert: "This subject is used by courses or teacher assignments and cannot be deleted."
    end
  rescue ActiveRecord::InvalidForeignKey
    redirect_to subjects_path, alert: "This subject is in use and cannot be deleted."
  end

  private

  def set_subject
    @subject = current_school.subjects.find(params[:id])
  end

  def subject_params
    params.expect(subject: %i[name code position])
  end
end
