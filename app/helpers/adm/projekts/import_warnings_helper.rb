module Adm::Projekts::ImportWarningsHelper
  # The warnings travel to the projekt page inside the session cookie, which
  # holds 4 KB for everything. A long list is replaced by a pointer to where it
  # can be read in full rather than raising CookieOverflow at the end of a
  # successful import.
  MAX_WARNINGS_FLASH_BYTES = 1200

  def import_warning_messages(projekt_import)
    Array(projekt_import.warnings).filter_map { |warning| warning["message"].presence }
  end

  # The whole list where the cookie can hold it, a pointer to full_list_url
  # where it cannot. The messages carry no markup of their own, so they are
  # escaped here; the flash partial sanitizes the result on the way out.
  def import_warnings_flash(projekt_import, full_list_url:)
    messages = import_warning_messages(projekt_import)
    return if messages.none?

    items = messages.map { |message| "<li>#{ERB::Util.html_escape(message)}</li>" }.join
    lead = t("adm.projekts.imports.warnings_flash.lead")
    full_list = "#{lead}<ul>#{items}</ul>"

    if full_list.bytesize <= MAX_WARNINGS_FLASH_BYTES
      return full_list
    end

    t(
      "adm.projekts.imports.warnings_flash.truncated_html",
      count: messages.size,
      url: full_list_url
    )
  end
end
