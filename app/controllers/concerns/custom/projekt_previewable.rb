# A hidden projekt can be shown to anyone who has its preview link
# (?preview_code=...). The projekt page remembers a valid code in the session,
# so what the page loads afterwards (popups of the map, phase tabs) is served
# the same way. A renewed preview code ends the preview, as for the link.
module ProjektPreviewable
  extend ActiveSupport::Concern

  PREVIEW_CODES_SESSION_KEY = :projekt_preview_codes
  REMEMBERED_PREVIEWS = 10

  private

    def projekt_previewable?(projekt)
      return false if projekt.blank?

      projekt.preview_code_valid?(requested_preview_code) ||
        projekt.preview_code_valid?(remembered_preview_codes[projekt.id.to_s])
    end

    def remember_projekt_preview(projekt)
      return unless projekt.present? && projekt.preview_code_valid?(requested_preview_code)

      codes = remembered_preview_codes.except(projekt.id.to_s)
      codes[projekt.id.to_s] = requested_preview_code
      session[PREVIEW_CODES_SESSION_KEY] = codes.to_a.last(REMEMBERED_PREVIEWS).to_h
    end

    def requested_preview_code
      code = params[:preview_code]
      code.presence if code.is_a?(String)
    end

    def remembered_preview_codes
      codes = session[PREVIEW_CODES_SESSION_KEY]
      codes.is_a?(Hash) ? codes : {}
    end
end
