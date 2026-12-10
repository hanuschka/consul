# One box (loan) inside a Mitmachbox phase: facts, firmware, schedule and Wi-Fi.
# Read-only; the forms for time windows and Wi-Fi networks live in their own
# controllers and return here.
class Adm::Projekts::MitmachboxBoxesController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxBoxScoped

  def show
    load_box
    return if performed?

    load_wifi_networks
    @breadcrumbs = box_breadcrumbs
  rescue Mitmachbox::Error => e
    # Rendered inline (status 200) so a failed write can redirect here without
    # a loop, like the tab's own GET.
    @mitmachbox_error = e
    @breadcrumbs = box_breadcrumbs
  end
end
