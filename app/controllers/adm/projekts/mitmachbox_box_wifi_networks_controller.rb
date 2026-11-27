# Wi-Fi networks of a box's loan, managed from the box page: add, replace the
# password (or make the network open), delete and move up or down. The
# platform API is org-wide, so the network id from the URL only selects among
# the networks this loan has (as the platform lists them): an id of another
# loan is "not found" before any write, and the id sent on is the platform's
# own, never the raw param. The password is write-only: it is never rendered,
# not even after a failed save, and Rails filters the parameter from the log.
class Adm::Projekts::MitmachboxBoxWifiNetworksController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxBoxScoped

  before_action :load_box
  before_action :require_wifi_editable
  before_action :load_wifi_networks
  before_action :set_network, only: %i[edit update destroy move_up move_down]

  def new
    @form = Mitmachbox::WifiForm.new
    @breadcrumbs = breadcrumbs_for_wifi(t(".title"))
  end

  def create
    @form = Mitmachbox::WifiForm.new(form_params)
    return render_form(:new) unless @form.valid?(:create)

    mitmachbox_client.wifi_networks.create(@assignment["id"], ssid: @form.ssid, password: @form.password_for_api)

    redirect_to box_path, notice: t("adm.projekts.mitmachbox.boxes.wifi.created", ssid: @form.ssid)
  rescue Mitmachbox::ValidationError => e
    render_platform_error(e, :new)
  end

  def edit
    @form = Mitmachbox::WifiForm.new
    @breadcrumbs = breadcrumbs_for_wifi(t(".title", ssid: @network["ssid"]))
  end

  def update
    @form = Mitmachbox::WifiForm.new(form_params)
    return render_form(:edit) unless @form.valid?(:update)

    mitmachbox_client.wifi_networks.update(@assignment["id"], @network["id"], password: @form.password_for_api)

    key = @form.open? ? "now_open" : "password_replaced"
    redirect_to box_path, notice: t("adm.projekts.mitmachbox.boxes.wifi.#{key}", ssid: @network["ssid"])
  rescue Mitmachbox::ValidationError => e
    render_platform_error(e, :edit)
  end

  def destroy
    mitmachbox_client.wifi_networks.delete(@assignment["id"], @network["id"])

    redirect_to box_path, notice: t("adm.projekts.mitmachbox.boxes.wifi.deleted", ssid: @network["ssid"])
  end

  def move_up
    move(-1)
  end

  def move_down
    move(1)
  end

  private

    def require_wifi_editable
      return if wifi_editable?

      redirect_to box_path, alert: t("adm.projekts.mitmachbox.boxes.wifi.#{wifi_gate_reason}")
    end

    def set_network
      @network = @wifi_networks.find { |network| network["id"].to_s == params[:id].to_s }
      return if @network

      redirect_to box_path, alert: t("adm.projekts.mitmachbox.errors.not_found")
    end

    # Swaps the network with its neighbour and sends the whole order, built
    # from the platform's current list. At the end of the list nothing moves.
    def move(offset)
      index = @wifi_networks.index(@network)
      target = index + offset
      return redirect_to(box_path) unless target.between?(0, @wifi_networks.size - 1)

      ids = @wifi_networks.map { |network| network["id"] }
      ids[index], ids[target] = ids[target], ids[index]
      mitmachbox_client.wifi_networks.reorder(@assignment["id"], ids)

      redirect_to box_path, notice: t("adm.projekts.mitmachbox.boxes.wifi.reordered")
    end

    def form_params
      params.require(:wifi_network).permit(:ssid, :password, :open)
    end

    # Re-render with 422 (Turbo drops a 200 render of a form submission; the
    # form carries data-turbo="false" as well). The password field is never
    # filled again.
    def render_form(template)
      @form.password = nil
      title = t("adm.projekts.mitmachbox_box_wifi_networks.#{template}.title", ssid: @network&.dig("ssid"))
      @breadcrumbs = breadcrumbs_for_wifi(title)
      render template, status: :unprocessable_entity
    end

    def render_platform_error(error, template)
      @platform_error = mitmachbox_error_message(error)
      render_form(template)
    end

    def breadcrumbs_for_wifi(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_deployments.title"), url: deployments_tab_path },
        { name: @assignment.dig("device", "serial"), url: box_path },
        { name: action_title }
      ]
    end
end
