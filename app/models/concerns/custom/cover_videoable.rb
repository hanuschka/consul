module CoverVideoable
  extend ActiveSupport::Concern

  included do
    has_one :cover_video, as: :cover_videoable, inverse_of: :cover_videoable, dependent: :destroy
    accepts_nested_attributes_for :cover_video, allow_destroy: true, update_only: true,
      reject_if: proc { |attributes|
        next false if attributes["_destroy"] == "1"

        attributes.delete("attachment") if attributes["attachment"].blank?
        attributes.delete("cached_attachment") if attributes["cached_attachment"].blank?

        !attributes.key?("attachment") && !attributes.key?("cached_attachment")
      }
  end

  def save(**options)
    super.tap { |result| cover_video&.cache_attachment_for_rerender unless result }
  end

  def update(attributes = {})
    super.tap { |result| cover_video&.cache_attachment_for_rerender unless result }
  end
end
