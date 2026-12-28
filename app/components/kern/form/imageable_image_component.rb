# The picture of a record in a form of /adm: the upload, the credit and the AI marker. Profile
# pictures take the credit away (credits: false), it is shown nowhere for them. A logo takes
# the AI marker away as well (ai_marker: false).
class Kern::Form::ImageableImageComponent < ApplicationComponent
  def initialize(form:, auto_submit: false, show_actions: true, crop: false,
                 crop_aspect_ratio: nil, credits: true, ai_marker: true)
    @form = form
    @auto_submit = auto_submit
    @show_actions = show_actions
    @crop = crop
    @crop_aspect_ratio = crop_aspect_ratio
    @credits = credits
    @ai_marker = ai_marker
  end

  private

    def imageable
      @form.object
    end

    def image
      imageable.image || imageable.build_image
    end
end
