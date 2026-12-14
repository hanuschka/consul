require "rails_helper"

describe "Adm order of the entries inside a homepage tile", type: :request do
  let(:admin) { create(:administrator).user }
  let(:content_card) { card("active_projekts") }
  # The newest project comes first in the tile, so the list reads Alpha, Beta, Gamma.
  let!(:projekts) do
    %w[Gamma Beta Alpha].map { |name| create(:projekt, name: name, show_in_homepage: true) }.reverse
  end

  def card(kind)
    SiteCustomization::ContentCard.get_or_create_for_homepage.find { |card| card.kind == kind }
  end

  # What the sortable list sends after a drop.
  def dropped(records)
    nodes = records.map { |record| { id: record.id.to_s, children: [] } }

    { tree: nodes }
  end

  def edit_page
    get edit_adm_site_customization_content_card_path(content_card)

    Capybara.string(response.body)
  end

  def listed_titles(page)
    page.all("#item-order tbody tr th[scope='row']").map { |cell| cell.text.strip }
  end

  before { login_as(admin) }

  describe "the list on the tile's edit page" do
    it "holds every entry the tile can show, ready for drag and drop" do
      page = edit_page

      expect(listed_titles(page)).to eq(%w[Alpha Beta Gamma])
      expect(page).to have_css(
        "#item-order tbody[data-controller='sortable']" \
        "[data-sortable-url-value='#{reorder_items_adm_site_customization_content_card_path(content_card)}']"
      )
      expect(page).to have_css(
        "#item-order tr[data-sortable-id='#{projekts.first.id}'] [data-sortable-handle]"
      )
    end

    it "carries the title of the backend in its header, not a missing translation" do
      edit_page

      expect(response.body).not_to include("Translation missing")
      expect(response.body).to include(I18n.t("adm.title"))
    end

    it "reloads in place after a move, while giving the order back reloads the page with its notice" do
      page = edit_page

      expect(page).to have_css("#item-order turbo-frame#item-order-list table")
      expect(page).to have_css(
        "turbo-frame#item-order-list tbody[data-sortable-frame-value='item-order-list']"
      )
      expect(page).to have_css(
        "turbo-frame#item-order-list form[action*='reset_item_order'][data-turbo-frame='_top']"
      )
      expect(page).to have_no_css("form[action*='move_item_down'][data-turbo-frame]")
    end

    it "gives every row named buttons to move it without a mouse, none past the ends" do
      page = edit_page
      rows = page.all("#item-order tbody tr")

      expect(rows.first).to have_no_css("form[action*='move_item_up']")
      expect(rows.first).to have_css(
        "form[action*='move_item_down'] button[aria-label='#{I18n.t(
          "adm.site_customization.content_cards.item_order.move_down", title: "Alpha"
        )}']"
      )
      expect(rows[1]).to have_css("form[action*='move_item_up'] button[aria-label]")
      expect(rows[1]).to have_css("form[action*='move_item_down'] button[aria-label]")
      expect(rows.last).to have_no_css("form[action*='move_item_down']")
    end

    it "says where the entries come from and how many of them visitors see" do
      content_card.update!(limit: 2)

      page = edit_page

      expect(page).to have_css(
        "#item-order p",
        text: I18n.t("adm.site_customization.content_cards.item_order.sources.active_projekts")
      )
      expect(page).to have_css(
        "#item-order p",
        text: I18n.t("adm.site_customization.content_cards.item_order.usage.limited", count: 2)
      )
    end

    it "numbers the entries and marks the ones within the tile's limit as shown" do
      content_card.update!(limit: 2)

      rows = edit_page.all("#item-order tbody tr")
      shown = I18n.t("adm.site_customization.content_cards.item_order.status.shown")
      hidden = I18n.t("adm.site_customization.content_cards.item_order.status.hidden")

      expect(rows.map { |row| row.all("td")[1].text.strip }).to eq(%w[1 2 3])
      expect(rows.first(2)).to all(have_css(".kern-badge", text: shown))
      expect(rows.last).to have_no_css(".kern-badge")
      expect(rows.last).to have_text(hidden)
    end

    it "marks every running poll as shown, since that tile has no limit" do
      poll_card = card("current_polls")
      poll_card.update!(limit: 1)
      4.times { create(:voting_phase, active: true, start_date: 1.week.ago, end_date: 1.week.from_now) }

      get edit_adm_site_customization_content_card_path(poll_card)
      rows = Capybara.string(response.body).all("#item-order tbody tr")

      expect(rows.size).to eq(4)
      expect(rows).to all(have_css(".kern-badge"))
    end

    it "shows what visitors see, without projects that are switched off" do
      create(:projekt, :deactivated, name: "Hidden", show_in_homepage: true)

      expect(listed_titles(edit_page)).to eq(%w[Alpha Beta Gamma])
    end

    it "has no arrow up in the first row, not even a hidden one that could be seen" do
      first_row = edit_page.all("#item-order tbody tr").first
      placeholder = first_row.find("span[aria-hidden='true'][style*='visibility: hidden']", match: :first)

      expect(placeholder).to have_css("span.material-symbols-outlined[style*='visibility: hidden']")
      expect(first_row).to have_no_css("button", text: "arrow_upward")
    end

    it "says so when the tile has nothing to show" do
      Projekt.update_all(show_in_homepage: false)

      page = edit_page

      expect(page).to have_css(
        "#item-order p",
        text: I18n.t("adm.site_customization.content_cards.item_order.empty")
      )
      expect(page).to have_no_css("#item-order table")
    end

    it "is missing on tiles without entries to put in order" do
      get edit_adm_site_customization_content_card_path(card("latest_resources"))

      expect(response).to have_http_status(:ok)
      expect(Capybara.string(response.body)).to have_no_css("#item-order")
    end
  end

  describe "drag and drop" do
    it "stores the order the list sends" do
      patch reorder_items_adm_site_customization_content_card_path(content_card),
            params: dropped(projekts.reverse), as: :json

      expect(response).to have_http_status(:ok)
      expect(content_card.reload.item_order).to eq(projekts.reverse.map(&:id))
      expect(listed_titles(edit_page)).to eq(%w[Gamma Beta Alpha])
    end

    it "is refused for a tile without entries to put in order" do
      other_card = card("latest_resources")

      patch reorder_items_adm_site_customization_content_card_path(other_card),
            params: dropped(projekts), as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(other_card.reload.item_order).to eq([])
    end
  end

  describe "moving by button" do
    it "swaps an entry with the one below and returns to the list with the focus on the same button" do
      patch move_item_down_adm_site_customization_content_card_path(content_card, item_id: projekts.first.id)

      expect(response).to redirect_to(
        edit_adm_site_customization_content_card_path(
          content_card, moved: projekts.first.id, direction: "down", anchor: "item-order"
        )
      )
      expect(content_card.reload.item_order).to eq([projekts[1].id, projekts[0].id, projekts[2].id])

      follow_redirect!
      page = Capybara.string(response.body)

      expect(listed_titles(page)).to eq(%w[Beta Alpha Gamma])
      expect(page).to have_css("button[autofocus]", count: 1)
      expect(page).to have_css(
        "tr[data-sortable-id='#{projekts.first.id}'] form[action*='move_item_down'] button[autofocus]"
      )
    end

    it "moves the focus to the other button once the entry has reached the end of the list" do
      patch move_item_up_adm_site_customization_content_card_path(content_card, item_id: projekts[1].id)
      follow_redirect!

      page = Capybara.string(response.body)

      expect(listed_titles(page)).to eq(%w[Beta Alpha Gamma])
      expect(page).to have_css(
        "tr[data-sortable-id='#{projekts[1].id}'] form[action*='move_item_down'] button[autofocus]"
      )
    end

    it "leaves the order alone at the ends of the list and for an entry the tile does not show" do
      patch move_item_up_adm_site_customization_content_card_path(content_card, item_id: projekts.first.id)
      patch move_item_down_adm_site_customization_content_card_path(content_card, item_id: projekts.last.id)
      patch move_item_down_adm_site_customization_content_card_path(content_card, item_id: 0)

      expect(response).to have_http_status(:found)
      expect(content_card.reload.item_order).to eq([])
    end
  end

  describe "giving the order back" do
    it "returns the tile to its own order" do
      content_card.update!(item_order: projekts.reverse.map(&:id))

      patch reset_item_order_adm_site_customization_content_card_path(content_card)

      expect(response).to redirect_to(
        edit_adm_site_customization_content_card_path(content_card, anchor: "item-order")
      )
      expect(flash[:notice]).to eq(I18n.t("adm.site_customization.content_cards.reset_item_order.notice"))
      expect(content_card.reload.item_order).to eq([])
      expect(listed_titles(edit_page)).to eq(%w[Alpha Beta Gamma])
    end
  end

  describe "access" do
    it "is closed to citizens" do
      login_as(create(:user))

      patch reorder_items_adm_site_customization_content_card_path(content_card),
            params: dropped(projekts.reverse), as: :json
      patch move_item_down_adm_site_customization_content_card_path(content_card, item_id: projekts.first.id)
      patch reset_item_order_adm_site_customization_content_card_path(content_card)

      expect(content_card.reload.item_order).to eq([])
    end
  end
end
