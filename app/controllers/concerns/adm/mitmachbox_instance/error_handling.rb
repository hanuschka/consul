# A failed platform write on the instance page returns to the tab it came from
# with the German alert. Reads never get here: every tab loads its data through
# section_data, which shows the unavailable hint instead of raising, so the
# redirect cannot loop.
module Adm::MitmachboxInstance::ErrorHandling
  extend ActiveSupport::Concern

  included do
    rescue_from ::Mitmachbox::Error, with: :handle_mitmachbox_instance_error
  end

  private

    def handle_mitmachbox_instance_error(error)
      redirect_to mitmachbox_instance_error_redirect_path, alert: localized_mitmachbox_instance_error_message(error)
    end

    # rescue_from runs outside the around_action that switches the locale.
    def localized_mitmachbox_instance_error_message(error)
      I18n.with_locale(current_locale) { mitmachbox_error_message(error) }
    end

    # Overridden per controller with the path of its own tab.
    def mitmachbox_instance_error_redirect_path
      adm_mitmachbox_path
    end
end
