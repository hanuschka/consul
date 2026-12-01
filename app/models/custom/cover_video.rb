class CoverVideo < ApplicationRecord
  include Attachable

  ACCEPTED_CONTENT_TYPES = %w[video/mp4 video/quicktime].freeze
  MAX_FILE_SIZE = 100

  enum :status, { processing: "processing", ready: "ready", failed: "failed" }

  belongs_to :user
  belongs_to :cover_videoable, polymorphic: true, touch: true

  validates :user_id, presence: true

  def self.max_file_size
    MAX_FILE_SIZE
  end

  def self.accepted_content_types
    ACCEPTED_CONTENT_TYPES
  end

  def self.humanized_accepted_content_types
    "MP4, MOV"
  end

  delegate :max_file_size, :accepted_content_types, to: :class

  private

    def association_name
      :cover_videoable
    end
end
