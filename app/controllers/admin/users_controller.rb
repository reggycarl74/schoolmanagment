module Admin
  class UsersController < ApplicationController
    before_action :require_administrator
    before_action :set_user, only: %i[edit update approve destroy]

    def index
      users = current_school.users.order(:role, :last_name, :first_name)
      if params[:query].present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(params[:query].strip)}%"
        users = users.where("first_name LIKE :query OR last_name LIKE :query OR email LIKE :query", query: pattern)
      end
      @pending_users = users.where(active: false).limit(100)
      @users = users.where(active: true).limit(100)
    end

    def new
      @user = current_school.users.new(role: :teacher)
      load_profiles
    end

    def create
      attributes = create_params
      role = attributes.delete(:role)
      @user = current_school.users.new(attributes.merge(active: true))
      unless User.roles.key?(role)
        @user.errors.add(:role, "must be selected")
        return render_new
      end
      @user.role = role
      if @user.password_confirmation.blank?
        @user.errors.add(:password_confirmation, "cannot be blank")
        return render_new
      end

      User.transaction do
        profile = selected_profile
        if profile
          profile.lock!
          linked = profile.is_a?(Teacher) ? profile.user_id.present? : User.exists?(profile.is_a?(Guardian) ? { guardian_id: profile.id } : { student_id: profile.id })
          if linked
            @user.errors.add(:base, "The selected profile already has a login account")
            raise ActiveRecord::RecordInvalid, @user
          end
          @user.guardian = profile if profile.is_a?(Guardian)
          @user.student = profile if profile.is_a?(Student)
        end
        @user.save!
        profile.update!(user: @user) if profile.is_a?(Teacher)
      end
      redirect_to admin_users_path, notice: "Account for #{@user.full_name} was created and is ready to sign in."
    rescue ActiveRecord::RecordInvalid
      render_new
    rescue ActiveRecord::RecordNotUnique
      @user.errors.add(:base, "This email or profile already has an account")
      render_new
    end

    def edit; end

    def update
      if password_params[:password].blank?
        @user.errors.add(:password, "cannot be blank")
        return render :edit, status: :unprocessable_entity
      end

      if @user.update(password_params)
        redirect_to admin_users_path, notice: "Password for #{@user.full_name} was changed successfully."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def approve
      @user.update!(active: true)
      redirect_to admin_users_path, notice: "#{@user.full_name}'s account was approved."
    end

    def destroy
      if @user.active?
        redirect_to admin_users_path, alert: "Only pending registration requests can be rejected."
      else
        @user.destroy!
        redirect_to admin_users_path, notice: "Registration request was rejected."
      end
    end

    private

    def set_user
      @user = current_school.users.find(params[:id])
    end

    def create_params
      params.expect(user: %i[first_name last_name email role password password_confirmation])
    end

    def selected_profile
      association, key = case @user.role
      when "teacher" then [ :teachers, :teacher_id ]
      when "parent" then [ :guardians, :guardian_id ]
      when "student" then [ :students, :student_id ]
      else return
      end
      id = params.dig(:user, key)
      current_school.public_send(association).find(id) if id.present?
    end

    def load_profiles
      @teachers = current_school.teachers.where(user_id: nil).order(:last_name, :first_name)
      @guardians = current_school.guardians.where.not(id: current_school.users.where.not(guardian_id: nil).select(:guardian_id)).order(:last_name, :first_name)
      @students = current_school.students.where.not(id: current_school.users.where.not(student_id: nil).select(:student_id)).order(:last_name, :first_name)
    end

    def render_new
      load_profiles
      render :new, status: :unprocessable_entity
    end

    def password_params
      params.expect(user: %i[password password_confirmation])
    end
  end
end
