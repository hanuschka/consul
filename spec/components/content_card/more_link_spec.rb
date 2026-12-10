require "rails_helper"

describe ContentCard::MoreLink, type: :component do
  let(:tile) do
    stub_const("MoreLinkProbeComponent", probe)
  end

  let(:probe) do
    Class.new(ApplicationComponent) do
      include ContentCard::MoreLink

      def initialize(preset, custom_page: nil, **params)
        @preset = preset
        @custom_page = custom_page
        @params = params
      end

      def call
        overview_url(@preset, **@params).to_s.html_safe
      end
    end
  end

  let(:landing_page) { double("landing page", id: 1, slug: "district") }

  def in_navigation(listed)
    allow(NavbarItem).to receive_message_chain(:for_landing_page, :where, :exists?).and_return(listed)
  end

  it "leads to the list of the platform on the homepage" do
    render_inline(tile.new("projekts", order: "index_order_all"))

    expect(page.text).to eq "/projekts?order=index_order_all"
  end

  it "knows the lists of polls and events" do
    render_inline(tile.new("polls"))

    expect(page.text).to eq "/polls"

    render_inline(tile.new("events"))

    expect(page.text).to eq "/events"
  end

  it "stays inside a landing page that offers the list in its navigation" do
    in_navigation(true)

    render_inline(tile.new("projekts", custom_page: landing_page, order: "index_order_all"))

    expect(page.text).to eq "/district/projekts?order=index_order_all"
  end

  it "gives no link on a landing page without the list in its navigation" do
    in_navigation(false)

    render_inline(tile.new("projekts", custom_page: landing_page))

    expect(page.text).to eq ""
  end
end
