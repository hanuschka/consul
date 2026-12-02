require "rails_helper"

# The instance page /adm/mitmachbox, tab Druckaufträge: every print order of
# the organisation as far as the platform shows it to this instance, read only.
describe "Adm Mitmachbox instance print orders", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:order_rows) do
    [
      { "id" => 5, "number" => "DA-2026-0005", "kind" => "tafel", "kind_label" => "A2-Folie 420 × 594 mm",
        "quantity" => 3, "status" => "versendet", "project_title" => "Neuer Marktplatz",
        "created_at" => "2026-11-25T09:30:00Z", "ordered_by" => "Anna" },
      { "id" => 4, "number" => "DA-2026-0004", "kind" => "foil", "kind_label" => "Projektfolie 380 × 280 mm",
        "quantity" => 1, "status" => "bestellt", "project_title" => "Stadtpark",
        "created_at" => "2026-11-20T23:30:00Z", "ordered_by" => "Anna" },
      { "id" => 3, "number" => "DA-2026-0003", "kind" => "tafel", "kind_label" => "A2-Folie 420 × 594 mm",
        "quantity" => 2, "status" => "storniert", "project_title" => "Spielplatz",
        "created_at" => "2026-11-01T09:30:00Z" }
    ]
  end
  let(:print_orders) do
    instance_double(Mitmachbox::Resources::PrintOrders, list_all: { "data" => order_rows, "meta" => { "page" => 1 } })
  end
  let(:client) { instance_double(Mitmachbox::Client, print_orders: print_orders) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def t_page(key, **options)
    I18n.t("adm.mitmachbox_instance.#{key}", locale: :de, **options)
  end

  def page_body
    get adm_mitmachbox_print_orders_path
    Capybara.string(response.body)
  end

  def table_rows
    page_body.all("#mmb-instance-print-orders tbody tr").map { |row| row.all("th, td").map { |cell| cell.text.squish } }
  end

  it "reads the first page of the organisation's orders" do
    page_body

    expect(response).to have_http_status(:ok)
    expect(print_orders).to have_received(:list_all).with(page: 1)
  end

  it "lists number, project, kind, quantity, status and date" do
    expect(page_body.all("#mmb-instance-print-orders thead th").map { |cell| cell.text.squish })
      .to eq t_page("print_orders.columns").split(" · ")

    expect(table_rows.first).to eq ["DA-2026-0005", "Neuer Marktplatz", "A2-Folie 420 × 594 mm", "3", "versendet", "25.11.2026"]
  end

  it "shows the order date in Berlin time" do
    expect(table_rows.second.last).to eq "21.11.2026"
  end

  it "translates the status values and shows an unknown one as sent" do
    order_rows.last["status"] = "neu_von_der_plattform"

    expect(table_rows.map { |row| row[4] }).to eq ["versendet", "bestellt", "neu_von_der_plattform"]
  end

  it "shows dashes for missing values" do
    order_rows.replace([{ "number" => "DA-1" }])

    expect(table_rows.first).to eq ["DA-1", "–", "–", "–", "–", "–"]
  end

  it "says so when there is no order" do
    order_rows.clear

    page = page_body

    expect(page).to have_text(t_page("print_orders.none"))
    expect(page).not_to have_css("#mmb-instance-print-orders")
  end

  it "escapes what the platform sends" do
    order_rows.first["project_title"] = "<script>alert(1)</script>"
    order_rows.first["kind_label"] = "<b>fett</b>"

    get adm_mitmachbox_print_orders_path

    expect(response.body).not_to include("<script>alert(1)</script>")
    expect(response.body).not_to include("<b>fett</b>")
    expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
  end

  it "reads malformed values without a 500" do
    allow(print_orders).to receive(:list_all).and_return(
      { "data" => [{ "number" => { "a" => 1 }, "quantity" => [1], "status" => {}, "created_at" => 5, "project_title" => ["x"] }, "kaputt"] }
    )

    page_body

    expect(response).to have_http_status(:ok)
  end

  it "shows unavailable instead of the list when the platform cannot be reached" do
    allow(print_orders).to receive(:list_all).and_raise(Mitmachbox::ConnectionError, "down")

    page = page_body

    expect(response).to have_http_status(:ok)
    expect(page).to have_text(t_page("unavailable"))
    expect(page).to have_css("nav.adm-menu li.active", text: t_page("pages.print_orders"))
  end

  it "is not available to a projekt manager" do
    login_as(create(:projekt_manager).user)

    get adm_mitmachbox_print_orders_path

    expect(response).to redirect_to(root_path)
    expect(Mitmachbox::Client).not_to have_received(:new)
  end

  it "shows the not-connected hint without a connection" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)

    get adm_mitmachbox_print_orders_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(t_page("not_connected"))
  end
end
