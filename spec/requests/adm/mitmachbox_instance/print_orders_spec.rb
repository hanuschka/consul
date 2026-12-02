require "rails_helper"

# The instance page /adm/mitmachbox, page Druckaufträge: every print order of
# the organisation as far as the platform shows it to this instance, read
# only, 25 a page, with three figures above (open, ordered this year, net sum
# this year) and the project of each order leading to the Tafel tab of its phase.
describe "Adm Mitmachbox instance print orders", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:order_rows) do
    [
      { "id" => 5, "number" => "DA-2026-0005", "kind" => "tafel", "kind_label" => "A2-Folie 420 × 594 mm",
        "quantity" => 3, "total_cents" => 3600, "status" => "versendet", "operator_note" => "Mit DHL unterwegs",
        "project_title" => "Neuer Marktplatz", "survey_ids" => [41], "created_at" => "2026-11-25T09:30:00Z",
        "ordered_by" => "Anna" },
      { "id" => 4, "number" => "DA-2026-0004", "kind" => "foil", "kind_label" => "Projektfolie 380 × 280 mm",
        "quantity" => 1, "total_cents" => 1250, "status" => "bestellt", "project_title" => "Stadtpark",
        "survey_ids" => [], "created_at" => "2026-11-20T23:30:00Z", "ordered_by" => "Anna" },
      { "id" => 3, "number" => "DA-2026-0003", "kind" => "tafel", "kind_label" => "A2-Folie 420 × 594 mm",
        "quantity" => 2, "total_cents" => 2400, "status" => "storniert", "project_title" => "Spielplatz",
        "created_at" => "2026-11-01T09:30:00Z" }
    ]
  end
  let(:summary) { { "year" => 2026, "open_count" => 1, "year_count" => 14, "year_total_cents" => 123_450 } }
  let(:meta) { { "page" => 1, "total_pages" => 1, "summary" => summary } }
  let(:print_orders) do
    instance_double(Mitmachbox::Resources::PrintOrders).tap do |double|
      allow(double).to receive(:list_all) { { "data" => order_rows, "meta" => meta } }
    end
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

  def page_body(**params)
    get adm_mitmachbox_print_orders_path(**params)
    Capybara.string(response.body)
  end

  def table_rows(**params)
    page_body(**params).all("#mmb-instance-print-orders tbody tr").map do |row|
      row.all("th, td").map { |cell| cell.text.squish }
    end
  end

  def figures(page)
    page.all(".mmb-instance-stats .adm-stat-pill").map do |pill|
      [pill.find(".adm-stat-pill__label").text.squish, pill.find(".adm-stat-pill__value").text.squish]
    end
  end

  describe "reading" do
    it "reads the first page of all orders" do
      page_body

      expect(response).to have_http_status(:ok)
      expect(print_orders).to have_received(:list_all).with(page: 1, status: nil)
    end

    it "passes page and a known status on" do
      page_body(page: 2, status: "bestellt")

      expect(print_orders).to have_received(:list_all).with(page: 2, status: "bestellt")
    end

    it "reads page 1 of all orders for an unknown status or a broken page" do
      page_body(page: "0", status: "weg")
      page_body(page: "abc")

      expect(print_orders).to have_received(:list_all).with(page: 1, status: nil).twice
    end
  end

  describe "the figures" do
    it "shows open orders, orders and net sum of the year" do
      expect(figures(page_body)).to eq [
        [t_page("print_orders.stats.open"), "1"],
        [t_page("print_orders.stats.year_count", year: 2026), "14"],
        [t_page("print_orders.stats.year_total", year: 2026), "1.234,50 €"]
      ]
    end

    it "leads from the open orders to the orders in progress" do
      expect(page_body).to have_link(href: adm_mitmachbox_print_orders_path(status: "bestellt"), class: "adm-stat-pill")
    end

    it "shows dashes when the platform sends no summary" do
      meta.delete("summary")

      expect(figures(page_body).map(&:last)).to eq %w[– – –]
    end

    it "shows dashes for malformed figures" do
      meta["summary"] = { "year" => "x", "open_count" => "2", "year_count" => nil, "year_total_cents" => 1.5 }

      page = page_body

      expect(figures(page).map(&:last)).to eq %w[– – –]
      expect(figures(page).second.first).to eq t_page("print_orders.stats.year_count", year: Date.current.year)
    end
  end

  describe "the table" do
    it "has the columns of the page" do
      expect(page_body.all("#mmb-instance-print-orders thead th").map { |cell| cell.text.squish })
        .to eq %w[number project kind total status ordered_by].map { |column| t_page("print_orders.columns.#{column}") }
    end

    it "shows number with day, project, pieces and kind, sum, status with note and orderer" do
      expect(table_rows.first).to eq [
        "DA-2026-0005 25.11.2026", "Neuer Marktplatz", "3 × A2-Folie 420 × 594 mm", "36,00 €",
        "versendet Mit DHL unterwegs", "Anna"
      ]
    end

    it "shows the day of the order in Berlin time" do
      expect(table_rows.second.first).to eq "DA-2026-0004 21.11.2026"
    end

    it "marks the status as a badge and shows an unknown one as sent" do
      order_rows.last["status"] = "neu_von_der_plattform"

      page = page_body

      expect(page.all("#mmb-instance-print-orders .kern-badge").map { |badge| badge.text.squish }).to eq %w[versendet bestellt]
      expect(page).to have_css("#mmb-instance-print-orders .kern-badge--success", text: "versendet")
      expect(page).to have_css("#mmb-instance-print-orders .kern-badge--warning", text: "bestellt")
      expect(page.all("#mmb-instance-print-orders tbody tr").last).to have_text("neu_von_der_plattform")
    end

    it "leads from the project to the Tafel tab of the phase with its survey" do
      phase = create(:mitmachbox_phase, mitmachbox_survey_id: "41")

      expect(page_body).to have_link("Neuer Marktplatz", href: mitmachbox_tafel_adm_projekts_phase_path(phase))
    end

    it "shows the project without a link when no phase has its survey" do
      create(:mitmachbox_phase, mitmachbox_survey_id: "99")

      page = page_body

      expect(page).to have_text("Neuer Marktplatz")
      expect(page).not_to have_link("Neuer Marktplatz")
      expect(page).not_to have_link("Stadtpark")
    end

    it "shows dashes for missing values" do
      order_rows.replace([{ "number" => "DA-1" }])

      expect(table_rows.first).to eq ["DA-1 –", "–", "– × –", "–", "–", "–"]
    end
  end

  describe "the details" do
    it "folds what was entered for the order, the billing address marked" do
      order_rows.first.merge!(
        "delivery_address" => "Rathaus\nMarktplatz 1", "contact_name" => "Ina", "contact_phone" => "0123",
        "billing_address" => "Kämmerei\nPostfach 2", "order_reference" => "B-77", "message" => "Bitte bis Freitag"
      )

      details = page_body.find("#mmb-instance-print-orders tbody tr:first-child details.mmb-instance-order-details")

      expect(details).to have_css("summary", text: t_page("print_orders.details.toggle"))
      expect(details.all("dt", visible: :all).map { |term| term.text(:all) }).to eq(
        %w[delivery_address contact billing_address order_reference message].map { |key| t_page("print_orders.details.#{key}") }
      )
      expect(details.all("dd", visible: :all).map { |value| value.text(:all) }).to eq ["Rathaus\nMarktplatz 1", "Ina, 0123", "Kämmerei\nPostfach 2", "B-77", "Bitte bis Freitag"]
      expect(details).to have_css(".mmb-instance-order-details__mark dt", text: t_page("print_orders.details.billing_address"), visible: :all)
    end

    it "leaves blank lines out and has no details without any" do
      order_rows.first.merge!("delivery_address" => "Rathaus", "contact_name" => " ", "billing_address" => "")

      page = page_body

      expect(page.all("#mmb-instance-print-orders tbody tr:first-child dt", visible: :all).map { |term| term.text(:all) })
        .to eq [t_page("print_orders.details.delivery_address")]
      expect(page).not_to have_css("#mmb-instance-print-orders tbody tr:nth-child(2) details", visible: :all)
    end
  end

  describe "filter and empty states" do
    it "says which orders it shows and leads back to all" do
      page = page_body(status: "bestellt")

      expect(page).to have_text(t_page("print_orders.filtered.bestellt"))
      expect(page).to have_link(t_page("print_orders.filtered.all"), href: adm_mitmachbox_print_orders_path)
    end

    it "says when there is no order in progress" do
      order_rows.clear

      page = page_body(status: "bestellt")

      expect(page).to have_text(t_page("print_orders.none_filtered.bestellt"))
      expect(page).not_to have_text(t_page("print_orders.none_hint"))
    end

    it "explains where to order and leads to the Mitmachbox phases when there is no order" do
      order_rows.clear

      page = page_body

      expect(page).to have_text(t_page("print_orders.none"))
      expect(page).to have_text(t_page("print_orders.none_hint"))
      expect(page).to have_link(href: adm_mitmachbox_path(anchor: "mmb-instance-phases"))
      expect(page).not_to have_css("#mmb-instance-print-orders")
      expect(figures(page).size).to eq 3
    end
  end

  describe "pages" do
    it "has no page navigation on one page" do
      expect(page_body).not_to have_css("nav[aria-label='#{t_page("print_orders.pages")}']")
    end

    it "leads to the page before and after, keeping the filter" do
      meta.merge!("page" => 2, "total_pages" => 3)

      page = page_body(page: 2, status: "versendet")

      nav = page.find("nav[aria-label='#{t_page("print_orders.pages")}']")
      expect(nav).to have_text(t_page("print_orders.page_of", page: 2, pages: 3))
      expect(nav).to have_link(href: adm_mitmachbox_print_orders_path(page: 1, status: "versendet"))
      expect(nav).to have_link(href: adm_mitmachbox_print_orders_path(page: 3, status: "versendet"))
    end

    it "has no next link on the last page" do
      meta.merge!("page" => 3, "total_pages" => 3)

      nav = page_body(page: 3).find("nav[aria-label='#{t_page("print_orders.pages")}']")

      expect(nav).to have_link(href: adm_mitmachbox_print_orders_path(page: 2))
      expect(nav).not_to have_link(href: adm_mitmachbox_print_orders_path(page: 4))
    end
  end

  it "has the hint in the header and no second heading" do
    page = page_body

    expect(page).to have_text(t_page("print_orders.hint"))
    expect(response.body).not_to include("Print Orders")
  end

  it "escapes what the platform sends" do
    order_rows.first["project_title"] = "<script>alert(1)</script>"
    order_rows.first["kind_label"] = "<b>fett</b>"
    order_rows.first["message"] = "<i>kursiv</i>"
    order_rows.first["operator_note"] = "<u>Notiz</u>"

    get adm_mitmachbox_print_orders_path

    expect(response.body).not_to include("<script>alert(1)</script>")
    expect(response.body).not_to include("<b>fett</b>")
    expect(response.body).not_to include("<i>kursiv</i>")
    expect(response.body).not_to include("<u>Notiz</u>")
    expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
  end

  it "reads malformed values without a 500" do
    allow(print_orders).to receive(:list_all).and_return(
      { "data" => [{ "number" => { "a" => 1 }, "quantity" => [1], "status" => {}, "created_at" => 5,
                     "project_title" => ["x"], "survey_ids" => "41", "total_cents" => "9", "operator_note" => 3,
                     "delivery_address" => ["x"] }, "kaputt"],
        "meta" => { "total_pages" => "3", "summary" => "kaputt" } }
    )

    page_body

    expect(response).to have_http_status(:ok)
  end

  it "reads an answer that is no hash without a 500" do
    allow(print_orders).to receive(:list_all).and_return("kaputt")

    page = page_body

    expect(response).to have_http_status(:ok)
    expect(page).to have_text(t_page("print_orders.none"))
  end

  it "shows unavailable instead of the list when the platform cannot be reached" do
    allow(print_orders).to receive(:list_all).and_raise(Mitmachbox::ConnectionError, "down")

    page = page_body

    expect(response).to have_http_status(:ok)
    expect(page).to have_text(t_page("unavailable"))
    expect(page).not_to have_css(".mmb-instance-stats")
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
