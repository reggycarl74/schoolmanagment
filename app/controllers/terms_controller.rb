class TermsController < ApplicationController
  before_action :require_administrator
  before_action :set_term, only: %i[edit update destroy]

  def create
    year = current_school.academic_years.find(params.expect(term: [ :academic_year_id ])[:academic_year_id])
    @term = year.terms.new(term_params)
    if @term.save
      redirect_to school_setting_path, notice: "Report term was created."
    else
      render_form
    end
  end

  def edit
    @academic_years = current_school.academic_years.order(name: :desc)
  end

  def update
    if @term.update(term_params)
      redirect_to school_setting_path, notice: "Report term was updated."
    else
      render_form
    end
  end

  def destroy
    if @term.destroy
      redirect_to school_setting_path, notice: "Report term was deleted."
    else
      redirect_to school_setting_path, alert: "This term is in use by classes, courses, or report comments and cannot be deleted."
    end
  rescue ActiveRecord::InvalidForeignKey
    redirect_to school_setting_path, alert: "This term is in use and cannot be deleted."
  end

  private

  def set_term
    @term = Term.joins(:academic_year).where(academic_years: { school_id: current_school.id }).find(params[:id])
  end

  def term_params
    params.expect(term: %i[name position starts_on ends_on reopening_date])
  end

  def render_form
    @academic_years = current_school.academic_years.order(name: :desc)
    render :edit, status: :unprocessable_entity
  end
end
