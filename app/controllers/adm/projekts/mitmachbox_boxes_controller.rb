# One box (loan) inside a Mitmachbox phase: facts, firmware, schedule and Wi-Fi.
# Read-only; the forms for time windows and Wi-Fi networks live in their own
# controllers and return here.
class Adm::Projekts::MitmachboxBoxesController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxBoxScoped

  def show
    load_box
    return if performed?

    load_wifi_networks
    @breadcrumbs = breadcrumbs_for_box
  rescue Mitmachbox::Error => e
    # Rendered inline (status 200) so a failed write can redirect here without
    # a loop, like the tab's own GET.
    @mitmachbox_error = e
    @breadcrumbs = breadcrumbs_for_box
  end

  private

    def breadcrumbs_for_box
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_deployments.title"), url: deployments_tab_path },
        { name: @assignment&.dig("device", "serial") || t("adm.projekts.mitmachbox_boxes.show.title") }
      ]
    end
end
