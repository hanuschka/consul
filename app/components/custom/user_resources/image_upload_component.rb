class UserResources::ImageUploadComponent < ApplicationComponent
  def initialize(f, imageable:)
    @f = f
    @imageable = imageable
  end

  private

    # A module that defines custom.<scope>.form.image_upload.hint gets its size and
    # format advice as one line instead of the three default lines.
    def single_line_hint
      I18n.t("custom.#{i18n_scope}.form.image_upload.hint",
             size: @f.object.max_file_size,
             formats: accepted_formats.to_sentence(two_words_connector: formats_connector,
                                                   last_word_connector: formats_connector),
             default: nil)
    end

    def accepted_formats
      Setting.accepted_content_types_for("images")
    end

    def formats_connector
      " #{t("custom.user_resources.image_upload.formats_connector")} "
    end

    def i18n_scope
      case @imageable
      when Debate
        "debates"
      when Proposal
        "proposals"
      when Offer
        "offers"
      else
        "other"
      end
    end
end
