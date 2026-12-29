require "rails_helper"

# The page Boxen & Leihe of the Mitmachbox area: the loan figures of a year, the
# active loans with their actions (extend, DHL return label) and the
# organisation's requests. Ordering a box, extending a loan and the return label
# of a loan each have a page of their own below it.
describe "Adm Mitmachbox instance boxes", type: :request do
  let(:admin) do
    create(:administrator).user.tap { |user| user.update_columns(locale: "de", username: "Anna Beispiel", email: "anna@beispiel.de") }
  end
  let(:current_year) { Mitmachbox.time_zone.today.year }
  let(:summary) do
    {
      "year" => current_year,
      "responses_count" => 1234,
      "return_labels_available" => true,
      "next_return" => { "assignment_id" => 7, "serial" => "0042", "ends_at" => "2026-12-15T00:00:00+01:00",
                         "last_day" => "2026-12-14", "days_left" => 14, "return_label" => false },
      "costs" => { "total_cents" => 123_456, "priced_loans" => 3, "unpriced_loans" => 2,
                   "cost_per_response_cents" => 1050 }
    }
  end
  let(:assignment_rows) do
    [
      { "id" => 7, "device" => { "id" => 1, "serial" => "0042" }, "starts_at" => "2026-11-15T00:00:00+01:00",
        "ends_at" => "2026-12-15T00:00:00+01:00", "status" => "active", "return_label" => false },
      { "id" => 8, "device" => { "id" => 2, "serial" => "0043" }, "starts_at" => "2026-10-01T00:00:00+02:00",
        "ends_at" => nil, "status" => "active", "return_label" => true }
    ]
  end
  let(:request_rows) do
    [
      { "id" => 3, "kind" => "order", "quantity" => 2, "package" => "monat", "wanted_from" => "2026-12-01",
        "wanted_until" => "2026-12-31", "status" => "offen", "operator_note" => nil,
        "created_at" => "2026-11-20T10:00:00Z", "requested_by" => "Anna Beispiel" },
      { "id" => 2, "kind" => "extension", "serial" => "0042", "assignment_id" => 7, "wanted_until" => "2027-01-15",
        "status" => "bestaetigt", "operator_note" => "Gern, bis Mitte Januar.",
        "created_at" => "2026-11-10T10:00:00Z" }
    ]
  end
  let(:loan_summary) { instance_double(Mitmachbox::Resources::LoanSummary, find: summary) }
  let(:assignments) do
    instance_double(Mitmachbox::Resources::Assignments,
                    list: { "data" => assignment_rows, "meta" => { "page" => 1 } },
                    find: assignment_rows.first)
  end
  let(:box_requests) do
    instance_double(Mitmachbox::Resources::BoxRequests,
                    list: { "data" => request_rows, "meta" => { "page" => 1 } },
                    create: { "id" => 4 })
  end
  let(:return_labels) do
    instance_double(Mitmachbox::Resources::ReturnLabels,
                    create: { "ret_number" => "R1" }, label_pdf: "%PDF-1.4 label", qr_png: "\x89PNG qr".b)
  end
  let(:client) do
    instance_double(Mitmachbox::Client, loan_summary: loan_summary, assignments: assignments,
                                        box_requests: box_requests, return_labels: return_labels)
  end

  # The return label is offered inside the last 14 days of a loan, so the fixed
  # loan dates need a fixed "now" (13 days before the end of loan 7).
  around { |example| travel_to(Time.zone.local(2026, 12, 2, 10, 0)) { example.run } }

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

  def t_error(key)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", locale: :de)
  end

  def page_body(**params)
    get adm_mitmachbox_boxes_path(params)
    Capybara.string(response.body)
  end

  # "Antworten 1.234": label and value of each stat pill, without the icon.
  def stats(page)
    page.all(".mmb-instance-loan-stats .adm-stat-pill").map do |pill|
      "#{pill.find('.adm-stat-pill__label').text} #{pill.find('.adm-stat-pill__value').text}".squish
    end
  end

  def create_link_css(id)
    "a[href='#{adm_mitmachbox_new_return_label_path(id)}']"
  end

  describe "the loan summary" do
    it "reads the current year by default and shows responses, costs and cost per response in euros" do
      page = page_body

      expect(response).to have_http_status(:ok)
      expect(loan_summary).to have_received(:find).with(year: current_year)
      expect(stats(page)).to eq ["#{t_page('boxes.responses')} 1.234", "#{t_page('boxes.costs')} 1.234,56 €",
                                 "#{t_page('boxes.cost_per_response')} 10,50 €", "Leihen ohne Preis 2"]
    end

    it "reads another year from ?year= and offers the years as links" do
      page = page_body(year: 2025)

      expect(loan_summary).to have_received(:find).with(year: 2025)
      expect(page).to have_css("a[href='#{adm_mitmachbox_boxes_path(year: current_year)}']", text: current_year.to_s)
      expect(page).to have_css("[aria-current='page']", text: "2025")
    end

    it "falls back to the current year for a year that is not one" do
      %w[abc 12 1999999 -5].each do |value|
        page_body(year: value)

        expect(response).to have_http_status(:ok)
        expect(loan_summary).to have_received(:find).with(year: current_year).at_least(:once)
      end
    end

    it "counts the loans without a price in a pill of their own when there are some" do
      expect(stats(page_body)).to include("Leihen ohne Preis 2")
    end

    it "says one loan in the singular" do
      summary["costs"]["unpriced_loans"] = 1

      expect(stats(page_body)).to include("Leihe ohne Preis 1")
    end

    it "leaves the unpriced note out when every loan has a price" do
      summary["costs"]["unpriced_loans"] = 0

      expect(page_body).not_to have_text("ohne Preis")
    end

    it "shows no costs block when the platform sends no costs" do
      summary.delete("costs")

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_css(".adm-stat-pill", text: t_page("boxes.responses"))
      expect(page).not_to have_css(".adm-stat-pill", text: t_page("boxes.costs"))
      expect(page).not_to have_css(".adm-stat-pill", text: t_page("boxes.cost_per_response"))
    end

    it "shows no next return line, Home has it" do
      expect(page_body).not_to have_text("Nächste Rückgabe")
    end

    it "shows a dash for a cost per response the platform could not compute" do
      summary["costs"]["cost_per_response_cents"] = nil

      expect(stats(page_body)).to include("#{t_page('boxes.cost_per_response')} –")
    end

    it "never answers 500 for malformed values" do
      summary.replace("responses_count" => { "a" => 1 }, "costs" => { "total_cents" => [1], "unpriced_loans" => {} },
                      "next_return" => { "serial" => { "x" => 1 }, "last_day" => 5, "days_left" => {} })

      page_body

      expect(response).to have_http_status(:ok)

      summary.replace("costs" => "viel", "next_return" => "bald")

      page_body

      expect(response).to have_http_status(:ok)
    end

    it "shows unavailable for the figures when their read fails, and still the loans" do
      allow(loan_summary).to receive(:find).and_raise(Mitmachbox::ConnectionError, "down")

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("unavailable"))
      expect(page).to have_text("0042")
    end
  end

  describe "the page" do
    it "names itself once with a one-sentence hint and offers ordering a box top right" do
      page = page_body

      expect(page).to have_css("h1", text: t_page("pages.boxes"))
      expect(page).to have_css(".adm-hint .adm-hint__text", text: t_page("boxes.hint"))
      expect(page).to have_css(".adm-page-title-row a.kern-btn--primary[href='#{adm_mitmachbox_box_order_path}']", text: t_page("boxes.request.title_order"))
      expect(page).not_to have_css("form#mmb-instance-order-form")
      expect(page).not_to have_css("form#mmb-instance-extension-form")
    end
  end

  describe "the loans" do
    it "lists the active loans with box, period and status" do
      page = page_body

      expect(assignments).to have_received(:list).with(status: "active", page: 1, per_page: 200)
      expect(page).to have_css("h2", text: t_page("boxes.assignments"))
      rows = page.all("#mmb-instance-assignments tbody tr").map { |row| row.text.squish }
      expect(rows.first).to include("0042", "15.11.2026 bis 14.12.2026", t_page("boxes.assignment_statuses.active"))
      expect(rows.second).to include("0043", "ab 01.10.2026")
    end

    it "reads every page of the active loans, not only the first" do
      first = { "data" => [assignment_rows.first], "meta" => { "total_pages" => 2 } }
      second = { "data" => [assignment_rows.second], "meta" => { "total_pages" => 2 } }
      allow(assignments).to receive(:list).with(status: "active", page: 1, per_page: 200).and_return(first)
      allow(assignments).to receive(:list).with(status: "active", page: 2, per_page: 200).and_return(second)

      rows = page_body.all("#mmb-instance-assignments tbody tr").map { |row| row.text.squish }

      expect(rows.size).to eq 2
      expect(rows.second).to include("0043")
    end

    it "escapes what the platform sends" do
      assignment_rows.first["device"]["serial"] = "<script>alert(1)</script>"

      get adm_mitmachbox_boxes_path

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
    end

    it "shows unavailable for the loans when their read fails, and still the figures" do
      allow(assignments).to receive(:list).and_raise(Mitmachbox::ApiError.new(http_status: 502))

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("unavailable"))
      expect(page).to have_css(".adm-stat-pill", text: t_page("boxes.responses"))
    end

    it "offers extending in the row of a loan with an end only" do
      page = page_body

      expect(page).to have_link(t_page("boxes.request.extend"), href: adm_mitmachbox_box_extension_path(7))
      expect(page).not_to have_link(href: adm_mitmachbox_box_extension_path(8))
    end

    it "shows an empty state when no box is on loan" do
      assignment_rows.clear

      page = page_body

      expect(page).to have_css(".adm-empty-state__title", text: t_page("boxes.assignments_none"))
      expect(page).not_to have_css("#mmb-instance-assignments")
    end

    it "reads a loan list that is not a list as empty" do
      allow(assignments).to receive(:list).and_return({ "data" => "kaputt" })

      page_body

      expect(response).to have_http_status(:ok)
    end
  end

  describe "the return label" do
    def label_page(id = 7)
      get adm_mitmachbox_new_return_label_path(id)
      Capybara.string(response.body)
    end

    it "offers creating it in the row as a button to its own page" do
      expect(page_body).to have_css(create_link_css(7), text: t_page("boxes.return_label.create"))
    end

    it "has its own page with the box, the way back and the form, prefilled with organisation, name and email" do
      Setting["org_name"] = "Stadt Beispiel"

      page = label_page

      expect(response).to have_http_status(:ok)
      expect(assignments).to have_received(:find).with("7")
      expect(page).to have_css("h1", text: t_page("boxes.return_label.create"))
      expect(page).to have_css(".adm-hint .adm-hint__text", text: t_page("boxes.return_label.hint"))
      expect(page).to have_link(t_page("pages.boxes"), href: adm_mitmachbox_boxes_path)
      expect(page).to have_link(t_page("boxes.request.cancel"), href: adm_mitmachbox_boxes_path)
      expect(page).to have_text("Box 0042")
      expect(page).not_to have_css("details")
      form = page.find("form[action='#{adm_mitmachbox_return_label_path(7)}']", visible: :all)

      expect(form.text(:all)).to include(t_page("boxes.return_label.shipper"))
      expect(form.find_field("shipper[name1]", visible: :all).value).to eq "Anna Beispiel"
      expect(form.find_field("shipper[name2]", visible: :all).value).to eq "Stadt Beispiel"
      expect(form.find_field("shipper[email]", visible: :all).value).to eq "anna@beispiel.de"
      expect(form).to have_button(t_page("boxes.return_label.create"), visible: :all)
    end

    it "prefills the name from first and last name when the account has both" do
      admin.update_columns(first_name: "Anna", last_name: "Muster", username: "amuster")

      form = label_page.find("form[action='#{adm_mitmachbox_return_label_path(7)}']", visible: :all)

      expect(form.find_field("shipper[name1]", visible: :all).value).to eq "Anna Muster"
    end

    it "falls back to the username when first or last name is missing" do
      admin.update_columns(first_name: "Anna", last_name: nil, username: "amuster")

      form = label_page.find("form[action='#{adm_mitmachbox_return_label_path(7)}']", visible: :all)

      expect(form.find_field("shipper[name1]", visible: :all).value).to eq "amuster"
    end

    it "cuts the organisation to the platform's 50 characters and sets the platform's limits on the fields" do
      Setting["org_name"] = "Stadtverwaltung der sehr langen Beispielgemeinde am Fluss und See"

      form = label_page.find("form[action='#{adm_mitmachbox_return_label_path(7)}']", visible: :all)
      name2 = form.find_field("shipper[name2]", visible: :all)
      postal_code = form.find_field("shipper[postal_code]", visible: :all)

      expect(name2.value.length).to eq 50
      expect(name2[:maxlength]).to eq "50"
      expect(postal_code[:pattern]).to eq '\d{5}'
      expect(postal_code[:inputmode]).to eq "numeric"
    end

    it "guards the submit with Stimulus, as the platform buys a label per request" do
      form = label_page.find("form[action='#{adm_mitmachbox_return_label_path(7)}']", visible: :all)
      button = form.find("button[type='submit']", visible: :all)

      expect(form["data-controller"]).to eq "adm--mitmachbox-submit-guard"
      expect(form["data-action"]).to include("submit->adm--mitmachbox-submit-guard#disable")
      expect(form["data-adm--mitmachbox-submit-guard-busy-text-value"]).to eq "Wird erstellt …"
      expect(form["data-turbo"]).to eq "false"
      expect(button["data-adm--mitmachbox-submit-guard-target"]).to eq "submit"
      expect(button["disabled"]).to be_nil
      expect(button["data-disable-with"]).to be_nil
    end

    it "returns to the list with the platform's reason when the loan cannot be read" do
      allow(assignments).to receive(:find).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

      get adm_mitmachbox_new_return_label_path(99)

      expect(response).to redirect_to(adm_mitmachbox_boxes_path)
      expect(flash[:alert]).to be_present
    end

    it "is not available to a projekt manager" do
      login_as(create(:projekt_manager).user)

      get adm_mitmachbox_new_return_label_path(7)

      expect(response).to redirect_to(root_path)
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    describe "when the platform would refuse it, the button in the row" do
      let(:hint_pattern) { /Rücksendeschein ab/ }

      def create_form_css(id)
        create_link_css(id)
      end

      it "offers it with 13 days left, without a hint" do
        page = page_body

        expect(page).to have_css(create_form_css(7), visible: :all)
        expect(page).not_to have_text(hint_pattern)
      end

      it "offers it with exactly 14 days left" do
        assignment_rows.first["ends_at"] = "2026-12-16T10:00:00+01:00"

        page = page_body

        expect(page).to have_css(create_form_css(7), visible: :all)
        expect(page).not_to have_text(hint_pattern)
      end

      it "hides it a minute later, with the hint naming that day" do
        assignment_rows.first["ends_at"] = "2026-12-16T10:01:00+01:00"

        page = page_body

        expect(page).not_to have_css(create_form_css(7), visible: :all)
        expect(page).to have_text(t_page("boxes.return_label.later", date: "02.12.2026"))
      end

      it "hides it for a loan without an end, without a hint" do
        assignment_rows.first["ends_at"] = nil

        page = page_body

        expect(page).not_to have_css(create_form_css(7), visible: :all)
        expect(page).not_to have_text(hint_pattern)
      end

      it "hides it for a loan with an end that does not read, without a 500" do
        assignment_rows.first["ends_at"] = "bald"

        page = page_body

        expect(response).to have_http_status(:ok)
        expect(page).not_to have_css(create_form_css(7), visible: :all)
        expect(page).not_to have_text(hint_pattern)
      end

      it "hides it for a loan that already ended" do
        assignment_rows.first["ends_at"] = "2026-12-01T00:00:00+01:00"

        page = page_body

        expect(page).not_to have_css(create_form_css(7), visible: :all)
        expect(page).not_to have_text(hint_pattern)
      end

      it "hides it when the platform says return labels are not available, without a hint" do
        summary["return_labels_available"] = false
        assignment_rows.first["ends_at"] = "2027-02-01T00:00:00+01:00"

        page = page_body

        expect(page).not_to have_css(create_form_css(7), visible: :all)
        expect(page).not_to have_text(hint_pattern)
      end

      it "hides it with the hint from when the label can be created while more than 14 days are left" do
        assignment_rows.first["ends_at"] = "2027-01-01T00:00:00+01:00"

        page = page_body

        expect(page).not_to have_css(create_form_css(7), visible: :all)
        expect(page).to have_text("Rücksendeschein ab 18.12.2026")
      end

      it "names the day in the platform's time zone" do
        # 14 days before 31.12. 23:30 Berlin is 17.12. 23:30 Berlin (22:30 UTC).
        assignment_rows.first["ends_at"] = "2026-12-31T22:30:00Z"

        expect(page_body).to have_text("Rücksendeschein ab 17.12.2026")
      end

      it "offers it when the loan summary is unavailable" do
        allow(loan_summary).to receive(:find).and_raise(Mitmachbox::ConnectionError, "down")

        page = page_body

        expect(page).to have_css(create_form_css(7), visible: :all)
        expect(page).to have_text(t_page("unavailable"))
      end

      it "offers it when the summary does not say whether labels are available" do
        summary.delete("return_labels_available")

        expect(page_body).to have_css(create_form_css(7), visible: :all)
      end

      it "keeps the downloads of a loan that has a label, with no form and no hint" do
        assignment_rows.first["ends_at"] = "2027-02-01T00:00:00+01:00"
        assignment_rows.first["return_label"] = true

        page = page_body

        expect(page).to have_link(href: adm_mitmachbox_return_label_pdf_path(7))
        expect(page).not_to have_css(create_form_css(7), visible: :all)
        expect(page).not_to have_text(hint_pattern)
      end

      it "shows the hint in English" do
        admin.update_columns(locale: "en")
        assignment_rows.first["ends_at"] = "2027-01-01T00:00:00+01:00"

        expect(page_body).to have_text("Return label from 18.12.2026")
      end
    end

    it "offers the downloads for a loan that has one, and no create button" do
      page = page_body

      expect(page).to have_link(t_page("boxes.return_label.download"), href: adm_mitmachbox_return_label_pdf_path(8))
      expect(page).to have_link(t_page("boxes.return_label.qr"), href: adm_mitmachbox_return_label_qr_path(8))
      expect(page).not_to have_css(create_link_css(8))
      expect(page).not_to have_link(href: adm_mitmachbox_return_label_pdf_path(7))
    end

    it "offers both create button and downloads when the list does not say whether a label exists" do
      assignment_rows.each { |row| row.delete("return_label") }

      page = page_body

      expect(page).to have_css(create_link_css(7))
      expect(page).to have_link(href: adm_mitmachbox_return_label_pdf_path(7))
    end

    describe "creating" do
      let(:shipper) do
        { "name1" => "Anna Beispiel", "name2" => "Stadt Beispiel", "street" => "Hauptstraße", "house_number" => "1",
          "postal_code" => "12345", "city" => "Beispielstadt", "email" => "anna@beispiel.de" }
      end

      it "creates the label with the shipper fields and returns to the list with the note where it is" do
        post adm_mitmachbox_return_label_path(7), params: { shipper: shipper.merge("ignored" => "x") }

        expect(return_labels).to have_received(:create).with("7", shipper: shipper)
        expect(response).to redirect_to(adm_mitmachbox_boxes_path)
        expect(flash[:notice]).to eq t_page("boxes.return_label.created")
      end

      {
        "return_label_too_early" => "return_label_too_early",
        "loan_ended" => "loan_ended",
        "loan_unbounded" => "loan_unbounded"
      }.each do |code, key|
        it "answers #{code} with its German alert on the boxes tab" do
          allow(return_labels).to receive(:create)
            .and_raise(Mitmachbox::ValidationError.new(api_code: code, http_status: 422))

          post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

          expect(response).to redirect_to(adm_mitmachbox_boxes_path)
          expect(flash[:alert]).to eq t_error(key)
        end
      end

      describe "when the typed address is refused" do
        def refuse_with(code, details)
          allow(return_labels).to receive(:create)
            .and_raise(Mitmachbox::ValidationError.new(api_code: code, http_status: 422, details: details))
        end

        def refused_form(page, id = 7)
          page.find("form[action='#{adm_mitmachbox_return_label_path(id)}']", visible: :all)
        end

        it "re-renders its page with 422, the typed values and the field messages for shipper_invalid" do
          refuse_with("shipper_invalid", { "name1" => "Bitte Vor- und Nachname angeben.", "postal_code" => "Bitte eine fünfstellige Postleitzahl angeben." })

          post adm_mitmachbox_return_label_path(7), params: { shipper: shipper.merge("name1" => "Anna", "postal_code" => "123") }
          page = Capybara.string(response.body)
          form = refused_form(page)

          expect(response).to have_http_status(:unprocessable_entity)
          expect(form.find_field("shipper[name1]", visible: :all).value).to eq "Anna"
          expect(form.find_field("shipper[postal_code]", visible: :all).value).to eq "123"
          expect(form.find_field("shipper[street]", visible: :all).value).to eq "Hauptstraße"
          expect(page).to have_css("h1", text: t_page("boxes.return_label.create"))
          expect(page).to have_text("Box 0042")
          expect(form.text(:all)).to include(t_error("shipper_invalid"), "Bitte Vor- und Nachname angeben.",
                                             "Bitte eine fünfstellige Postleitzahl angeben.")
          expect(form).to have_css("#mmb-instance-shipper-7-name1-error", visible: :all)
        end

        it "re-renders with 422 and DHL's messages for dhl_rejected" do
          refuse_with("dhl_rejected", { "messages" => ["Straße nicht gefunden", "PLZ passt nicht"] })

          post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }
          page = Capybara.string(response.body)

          expect(response).to have_http_status(:unprocessable_entity)
          expect(refused_form(page).find_field("shipper[city]", visible: :all).value).to eq "Beispielstadt"
          expect(refused_form(page).text(:all)).to include(t_error("dhl_rejected"), "Straße nicht gefunden", "PLZ passt nicht")
        end

        it "escapes the field messages, DHL's messages and the typed values" do
          refuse_with("shipper_invalid", { "name1" => "<script>alert(1)</script>", "messages" => ["<b>fett</b>"] })

          post adm_mitmachbox_return_label_path(7), params: { shipper: shipper.merge("street" => "<img src=x onerror=alert(2)>") }

          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.body).not_to include("<script>alert(1)</script>")
          expect(response.body).not_to include("<b>fett</b>")
          expect(response.body).not_to include("<img src=x")
          expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
        end

        it "reads malformed details without a 500" do
          refuse_with("shipper_invalid", { "name1" => { "a" => 1 }, "messages" => "kaputt", "city" => [nil, 5] })

          post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

          expect(response).to have_http_status(:unprocessable_entity)
        end

        it "keeps the other 422 codes as redirects" do
          refuse_with("return_label_too_early", nil)

          post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

          expect(response).to redirect_to(adm_mitmachbox_boxes_path)
          expect(flash[:alert]).to eq t_error("return_label_too_early")
        end

        it "shows only the form of the loan it was sent for" do
          refuse_with("shipper_invalid", { "name1" => "Bitte Vor- und Nachname angeben." })
          allow(assignments).to receive(:find).with("8").and_return(assignment_rows.second)

          post adm_mitmachbox_return_label_path(8), params: { shipper: shipper }
          page = Capybara.string(response.body)

          expect(refused_form(page, 8).text(:all)).to include("Bitte Vor- und Nachname angeben.")
          expect(page).to have_text("Box 0043")
          expect(page).not_to have_css("form[action='#{adm_mitmachbox_return_label_path(7)}']")
        end
      end

      it "answers dhl_unavailable with its own text, not the maybe-created text" do
        allow(return_labels).to receive(:create)
          .and_raise(Mitmachbox::ApiError.new(api_code: "dhl_unavailable", http_status: 503))

        post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

        expect(response).to redirect_to(adm_mitmachbox_boxes_path)
        expect(flash[:alert]).to eq t_error("dhl_unavailable")
      end

      it "warns that the label may exist already when the answer never came (connection error), without a retry" do
        allow(return_labels).to receive(:create).and_raise(Mitmachbox::ConnectionError, "timeout")

        post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

        expect(response).to redirect_to(adm_mitmachbox_boxes_path)
        expect(flash[:alert]).to eq t_error("return_label_maybe_created")
        expect(return_labels).to have_received(:create).once
      end

      it "warns the same for a bare 504 from the gateway, without a retry" do
        allow(return_labels).to receive(:create).and_raise(Mitmachbox::ApiError.new(http_status: 504))

        post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

        expect(flash[:alert]).to eq t_error("return_label_maybe_created")
        expect(return_labels).to have_received(:create).once
      end

      it "warns the same for a bare 502 and a bare 503" do
        [502, 503].each do |status|
          allow(return_labels).to receive(:create).and_raise(Mitmachbox::ApiError.new(http_status: status))

          post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

          expect(flash[:alert]).to eq t_error("return_label_maybe_created")
        end
      end

      it "uses the plain text for any other error" do
        allow(return_labels).to receive(:create).and_raise(Mitmachbox::ApiError.new(http_status: 500))

        post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

        expect(flash[:alert]).to eq t_error("generic")
      end

      it "writes nothing without a connection" do
        allow(Mitmachbox).to receive(:configured?).and_return(false)

        post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

        expect(response).to redirect_to(adm_mitmachbox_path)
        expect(return_labels).not_to have_received(:create)
      end

      it "is not available to a projekt manager" do
        login_as(create(:projekt_manager).user)

        post adm_mitmachbox_return_label_path(7), params: { shipper: shipper }

        expect(response).to redirect_to(root_path)
        expect(return_labels).not_to have_received(:create)
      end
    end

    describe "downloading" do
      it "sends the PDF as an attachment named after the box" do
        get adm_mitmachbox_return_label_pdf_path(7)

        expect(return_labels).to have_received(:label_pdf).with("7")
        expect(response).to have_http_status(:ok)
        expect(response.body).to eq "%PDF-1.4 label"
        expect(response.media_type).to eq "application/pdf"
        expect(response.headers["Content-Disposition"]).to include("attachment", "ruecksendeschein-0042.pdf")
      end

      it "sends the QR code as a PNG named after the box" do
        get adm_mitmachbox_return_label_qr_path(7)

        expect(return_labels).to have_received(:qr_png).with("7")
        expect(response.media_type).to eq "image/png"
        expect(response.headers["Content-Disposition"]).to include("attachment", "ruecksendeschein-0042-qr.png")
      end

      it "keeps only safe characters of the serial in the file name" do
        assignment_rows.first["device"]["serial"] = "00/42 ../x"

        get adm_mitmachbox_return_label_pdf_path(7)

        expect(response.headers["Content-Disposition"]).to include("ruecksendeschein-0042x.pdf")
      end

      it "returns to the boxes tab with the German alert when there is no label" do
        allow(return_labels).to receive(:label_pdf)
          .and_raise(Mitmachbox::NotFoundError.new(api_code: "no_return_label", http_status: 404))

        get adm_mitmachbox_return_label_pdf_path(7)

        expect(response).to redirect_to(adm_mitmachbox_boxes_path)
        expect(flash[:alert]).to eq t_error("no_return_label")
      end

      it "is not available to a projekt manager" do
        login_as(create(:projekt_manager).user)

        get adm_mitmachbox_return_label_pdf_path(7)

        expect(response).to redirect_to(root_path)
        expect(return_labels).not_to have_received(:label_pdf)
      end
    end
  end

  describe "the request pages" do
    def order_page
      get adm_mitmachbox_box_order_path
      Capybara.string(response.body)
    end

    def extension_page(id = 7)
      get adm_mitmachbox_box_extension_path(id)
      Capybara.string(response.body)
    end

    it "has a page for ordering a box with the way back, reading nothing" do
      page = order_page
      order = page.find("form#mmb-instance-order-form[action='#{adm_mitmachbox_box_requests_path}']")

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("h1", text: t_page("boxes.request.title_order"))
      expect(page).to have_link(t_page("pages.boxes"), href: adm_mitmachbox_boxes_path)
      expect(page).to have_link(t_page("boxes.request.cancel"), href: adm_mitmachbox_boxes_path)
      expect(order).to have_field(t_page("boxes.request.fields.package"))
      expect(order).to have_field(t_page("boxes.request.fields.delivery_address"))
      expect(order).to have_button(t_page("boxes.request.submit"))
      expect(loan_summary).not_to have_received(:find)
      expect(assignments).not_to have_received(:list)
    end

    it "keeps Boxen & Leihe current in the menu on its pages" do
      expect(order_page).to have_css("nav.adm-menu li.active", text: t_page("pages.boxes"))
      expect(extension_page).to have_css("nav.adm-menu li.active", text: t_page("pages.boxes"))
    end

    it "has a page for extending one loan, naming its box and period" do
      page = extension_page
      extension = page.find("form#mmb-instance-extension-form[action='#{adm_mitmachbox_box_requests_path}']")

      expect(response).to have_http_status(:ok)
      expect(assignments).to have_received(:find).with("7")
      expect(page).to have_css("h1", text: t_page("boxes.request.title_extension"))
      expect(page).to have_text("Box 0042")
      expect(page).to have_text("15.11.2026 bis 14.12.2026")
      expect(extension.find("input[name='box_request[assignment_id]']", visible: :all).value).to eq "7"
      expect(extension).to have_field(t_page("boxes.request.fields.wanted_until"))
      expect(page).to have_link(t_page("boxes.request.cancel"), href: adm_mitmachbox_boxes_path)
    end

    it "returns to the list with the reason for a loan without an end" do
      allow(assignments).to receive(:find).with("8").and_return(assignment_rows.second)

      get adm_mitmachbox_box_extension_path(8)

      expect(response).to redirect_to(adm_mitmachbox_boxes_path)
      expect(flash[:alert]).to eq t_error("loan_unbounded")
    end

    it "guards the order and the extension form against a double submit" do
      [[order_page, "mmb-instance-order-form"], [extension_page, "mmb-instance-extension-form"]].each do |page, id|
        form = page.find("form##{id}")
        button = form.find("button[type='submit']")

        expect(form["data-controller"]).to eq "adm--mitmachbox-submit-guard"
        expect(form["data-action"]).to include("submit->adm--mitmachbox-submit-guard#disable")
        expect(form["data-adm--mitmachbox-submit-guard-busy-text-value"]).to eq "Wird gesendet …"
        expect(form["data-turbo"]).to eq "false"
        expect(button["data-adm--mitmachbox-submit-guard-target"]).to eq "submit"
        expect(button["disabled"]).to be_nil
      end
    end

    it "is not available to a projekt manager" do
      login_as(create(:projekt_manager).user)

      get adm_mitmachbox_box_order_path

      expect(response).to redirect_to(root_path)
    end

    describe "ordering a box" do
      let(:order_params) do
        { kind: "order", quantity: "2", package: "monat", wanted_from: "2026-12-01", wanted_until: "2026-12-31",
          delivery_address: "Hauptstraße 1, 12345 Beispielstadt", order_reference: "B-42", message: "Danke" }
      end

      it "sends exactly the permitted keys and names the admin's email in the flash" do
        post adm_mitmachbox_box_requests_path, params: { box_request: order_params.merge(status: "bestaetigt", operator_note: "x") }

        expect(box_requests).to have_received(:create).with(order_params)
        expect(response).to redirect_to(adm_mitmachbox_boxes_path)
        expect(flash[:notice]).to eq t_page("boxes.request.sent", email: "anna@beispiel.de")
      end

      it "leaves blank optional fields out" do
        post adm_mitmachbox_box_requests_path, params: { box_request: order_params.merge(order_reference: "", message: " ") }

        expect(box_requests).to have_received(:create).with(order_params.except(:order_reference, :message))
      end

      it "takes only the keys of an order, not the loan of an extension" do
        post adm_mitmachbox_box_requests_path, params: { box_request: order_params.merge(assignment_id: "7") }

        expect(box_requests).to have_received(:create).with(order_params)
      end

      it "re-renders its page with 422 and keeps the values on email_required" do
        allow(box_requests).to receive(:create)
          .and_raise(Mitmachbox::ValidationError.new(api_code: "email_required", http_status: 422))

        post adm_mitmachbox_box_requests_path, params: { box_request: order_params }
        page = Capybara.string(response.body)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(page).to have_text(t_error("email_required"))
        expect(page.find_field(t_page("boxes.request.fields.delivery_address")).value).to include("Hauptstraße 1")
        expect(page.find_field(t_page("boxes.request.fields.quantity")).value).to eq "2"
        expect(page.find_field(t_page("boxes.request.fields.order_reference")).value).to eq "B-42"
        expect(page).to have_css("h1", text: t_page("boxes.request.title_order"))
      end

      it "re-renders with 422 and the platform's message when a field is refused" do
        allow(box_requests).to receive(:create).and_raise(
          Mitmachbox::ValidationError.new(api_code: "unprocessable_entity", http_status: 422,
                                          api_message: "Lieferadresse muss ausgefüllt werden",
                                          details: { "delivery_address" => ["muss ausgefüllt werden"] })
        )

        post adm_mitmachbox_box_requests_path, params: { box_request: order_params.merge(delivery_address: "") }
        page = Capybara.string(response.body)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(page).to have_text("Lieferadresse muss ausgefüllt werden")
        expect(page.find_field(t_page("boxes.request.fields.quantity")).value).to eq "2"
      end

      it "escapes the kept values and the message" do
        allow(box_requests).to receive(:create).and_raise(
          Mitmachbox::ValidationError.new(api_code: "unprocessable_entity", http_status: 422, api_message: "<b>falsch</b>")
        )

        post adm_mitmachbox_box_requests_path, params: { box_request: order_params.merge(message: "<script>alert(1)</script>") }

        expect(response.body).not_to include("<script>alert(1)</script>")
        expect(response.body).not_to include("<b>falsch</b>")
      end

      it "returns to the boxes tab with the alert when the platform is down" do
        allow(box_requests).to receive(:create).and_raise(Mitmachbox::ConnectionError, "down")

        post adm_mitmachbox_box_requests_path, params: { box_request: order_params }

        expect(response).to redirect_to(adm_mitmachbox_boxes_path)
        expect(flash[:alert]).to be_present
      end

      it "is not available to a projekt manager" do
        login_as(create(:projekt_manager).user)

        post adm_mitmachbox_box_requests_path, params: { box_request: order_params }

        expect(response).to redirect_to(root_path)
        expect(box_requests).not_to have_received(:create)
      end

      it "takes a request without a kind as an order" do
        post adm_mitmachbox_box_requests_path, params: { box_request: order_params.except(:kind) }

        expect(box_requests).to have_received(:create).with(order_params)
      end
    end

    describe "extending a loan" do
      it "names the selected loan and sends only the keys of an extension" do
        post adm_mitmachbox_box_requests_path,
             params: { box_request: { kind: "extension", assignment_id: "7", wanted_until: "2027-01-15", message: "Bitte",
                                      quantity: "3", package: "jahr", delivery_address: "x" } }

        expect(box_requests).to have_received(:create)
          .with({ kind: "extension", assignment_id: "7", wanted_until: "2027-01-15", message: "Bitte" })
        expect(flash[:notice]).to eq t_page("boxes.request.sent", email: "anna@beispiel.de")
      end

      it "re-renders its page with 422 and keeps the loan and the date" do
        allow(box_requests).to receive(:create).and_raise(
          Mitmachbox::ValidationError.new(api_code: "unprocessable_entity", http_status: 422, api_message: "Bis-Datum zu früh")
        )

        post adm_mitmachbox_box_requests_path,
             params: { box_request: { kind: "extension", assignment_id: "7", wanted_until: "2026-01-01" } }
        page = Capybara.string(response.body)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(page).to have_text("Bis-Datum zu früh")
        expect(page).to have_css("h1", text: t_page("boxes.request.title_extension"))
        expect(page).to have_text("Box 0042")
        expect(page.find("input[name='box_request[assignment_id]']", visible: :all).value).to eq "7"
        expect(page.find_field(t_page("boxes.request.fields.wanted_until")).value).to eq "2026-01-01"
      end
    end
  end

  describe "the earlier requests" do
    it "lists kind, box or quantity, period, status and the operator's note" do
      page = page_body

      expect(box_requests).to have_received(:list).with(page: 1, per_page: 200)
      expect(page).to have_css("h2", text: t_page("boxes.requests"))
      rows = page.all("#mmb-instance-requests tbody tr").map { |row| row.text.squish }
      expect(rows.first).to include("Bestellung", "2", "31.12.2026", "20.11.2026")
      expect(rows.second).to include("Verlängerung", "0042", "15.01.2027", "Gern, bis Mitte Januar.")
    end

    it "reads every page of the requests, not only the first" do
      first = { "data" => [request_rows.first], "meta" => { "total_pages" => 2 } }
      second = { "data" => [request_rows.second], "meta" => "kaputt" }
      allow(box_requests).to receive(:list).with(page: 1, per_page: 200).and_return(first)
      allow(box_requests).to receive(:list).with(page: 2, per_page: 200).and_return(second)

      rows = page_body.all("#mmb-instance-requests tbody tr").map { |row| row.text.squish }

      expect(rows.size).to eq 2
      expect(rows.second).to include("Verlängerung")
    end

    it "translates the status values" do
      rows = page_body.all("#mmb-instance-requests tbody tr").map { |row| row.text.squish }

      expect(rows.first).to include("offen")
      expect(rows.second).to include("bestätigt")
    end

    it "shows an empty state when there is no request yet" do
      request_rows.clear

      expect(page_body).to have_css(".adm-empty-state__title", text: t_page("boxes.requests_none"))
    end

    it "escapes the operator's note" do
      request_rows.first["operator_note"] = "<script>alert(1)</script>"

      get adm_mitmachbox_boxes_path

      expect(response.body).not_to include("<script>alert(1)</script>")
    end

    it "shows unavailable when the read fails, and still the rest" do
      allow(box_requests).to receive(:list).and_raise(Mitmachbox::ConnectionError, "down")

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("unavailable"))
      expect(page).to have_css(".adm-stat-pill", text: t_page("boxes.responses"))
    end
  end

  it "marks Boxen & Leihe current" do
    expect(page_body).to have_css("nav.adm-menu li.active", text: t_page("pages.boxes"))
  end

  it "is not available to a projekt manager" do
    login_as(create(:projekt_manager).user)

    get adm_mitmachbox_boxes_path

    expect(response).to redirect_to(root_path)
    expect(Mitmachbox::Client).not_to have_received(:new)
  end

  it "shows the not-connected hint without a connection" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)

    get adm_mitmachbox_boxes_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(t_page("not_connected"))
    expect(Mitmachbox::Client).not_to have_received(:new)
  end
end
