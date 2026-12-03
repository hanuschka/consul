class CoverVideo < ApplicationRecord
  include Attachable

  ACCEPTED_CONTENT_TYPES = %w[video/mp4 video/quicktime video/webm].freeze
  MAX_FILE_SIZE = 100

  enum :status, { processing: "processing", ready: "ready", failed: "failed" }

  belongs_to :user
  belongs_to :cover_videoable, polymorphic: true, touch: true

  validates :user_id, presence: true

  before_save :restart_processing, if: :new_upload?
  after_save_commit :process_later, if: -> { @process_upload }, prepend: true

  def self.max_file_size
    MAX_FILE_SIZE
  end

  def self.accepted_content_types
    ACCEPTED_CONTENT_TYPES
  end

  def self.humanized_accepted_content_types
    "MP4, MOV, WebM, M4V"
  end

  delegate :max_file_size, :accepted_content_types, to: :class

  def playable?
    ready? && attachment.attached?
  end

  def still_frame(**transformations)
    attachment.preview(**transformations) if playable? && attachment.previewable?
  end

  private

    def association_name
      :cover_videoable
    end

    def new_upload?
      attachment_changes.key?("attachment") && !status_changed?
    end

    def restart_processing
      self.status = :processing
      @process_upload = true
    end

    def process_later
      @process_upload = false
      CoverVideos::ProcessJob.perform_later(self)
    end
end
