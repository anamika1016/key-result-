class User < ApplicationRecord
  # Devise modules for authentication
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable

  has_one :employee_detail
  has_one_attached :avatar
  has_many :help_desk_tickets, dependent: :destroy
  has_many :guest_house_bookings, dependent: :destroy
  has_many :guest_house_notifications, dependent: :destroy
  has_many :guest_house_waitlists, dependent: :destroy
  has_many :managed_guest_houses, class_name: "GuestHouse", foreign_key: :manager_user_id, dependent: :nullify
  has_many :employee_trainings, dependent: :destroy
  has_many :user_training_assignments, dependent: :destroy
  has_many :assigned_trainings, through: :user_training_assignments, source: :training
  has_many :user_training_progresses, dependent: :destroy


  # Server-side avatar validation
  validate :avatar_content_type, :avatar_file_size

  def avatar_content_type
    if avatar.attached? && !avatar.content_type.in?(%w[image/jpeg image/jpg image/png image/gif image/webp])
      errors.add(:avatar, "must be a JPEG, PNG, GIF, or WEBP image")
    end
  end

  def avatar_file_size
    if avatar.attached? && avatar.blob.byte_size > 10.megabytes
      errors.add(:avatar, "file size must be less than 10MB")
    end
  end

  ROLES = %w[employee hod l1_employer l2_employer]

  # Auto-strip employee_code before save
  before_validation :sanitize_employee_code

  def sanitize_employee_code
    self.employee_code = employee_code.strip if employee_code.present?
  end

  # Role helpers
  def employee?
    role == "employee"
  end

  def hod?
    role == "hod"
  end

  def l1_employer?
    role == "l1_employer"
  end

  def l2_employer?
    role == "l2_employer"
  end

  def mapped_employee_detail
    @mapped_employee_detail ||= employee_detail ||
      (email.present? ? EmployeeDetail.where("LOWER(TRIM(employee_email)) = ?", email.to_s.strip.downcase).order(:id).first : nil) ||
      EmployeeDetail.find_by(employee_code: employee_code) ||
      EmployeeDetail.where("REGEXP_REPLACE(TRIM(employee_code), '^0+', '') = ?", employee_code.to_s.strip.sub(/\A0+/, "")).order(:id).first
  end

  def display_name
    mapped_employee_detail&.employee_name.presence || partner_name.presence || email
  end

  # Designation from the employee master, or the one a partner portal sent at sign-in.
  def designation_label
    detail = mapped_employee_detail
    detail&.post.presence || detail&.position.presence || partner_designation.presence
  end

  # Company this user belongs to: a partner company code for partner accounts, else this portal's company.
  def company_code
    partner_company.presence || GuestHousePartners.company_code
  end

  def self.find_for_database_authentication(warden_conditions)
    conditions = warden_conditions.dup
    login = conditions.delete(:login)
    if login.present?
      value = login.strip.downcase
      where(conditions)
        .where(
          [
            "lower(email) = :value OR lower(employee_code) = :value",
            { value: value }
          ]
        )
        .first
    else
      # Fallback to standard email lookup if no login parameter
      where(conditions).first
    end
  end

  def name
    display_name
  end
end
