require "rails_helper"

# The hint that admins see on an empty content block. The server renders it
# (ContentBlocksHelper#wrap_with_admin_empty_hint), the studio builds the same box in the
# browser (studio/templates/contentBlockHTML.js); both have to stay alike, or the box
# changes its look after the first edit.
describe "Empty content block hint", type: :request do
  def hints
    Nokogiri::HTML(response.body).css(".content-block-empty-hint")
  end

  it "shows admins a slim hint with sign, title and one short sentence" do
    sign_in(create(:administrator).user)

    get root_path(locale: :de)

    expect(hints).not_to be_empty

    hint = hints.first

    expect(hint["role"]).to eq "note"
    expect(hint.at_css(".content-block-empty-hint--icon i")["class"]).to eq "fas fa-eye-slash"
    expect(hint.at_css(".content-block-empty-hint--title").text).to eq "Leerer Inhaltsblock"
    expect(hint.at_css(".content-block-empty-hint--description").text)
      .to eq I18n.t("custom.content_blocks.admin_empty_hint", locale: :de)
  end

  it "does not show the hint to visitors" do
    get root_path(locale: :de)

    expect(hints).to be_empty
  end

  it "builds the same box in the studio" do
    template = Rails.root.join("app/assets/javascripts/studio/templates/contentBlockHTML.js").read
    description = I18n.t("custom.content_blocks.admin_empty_hint", locale: :de)

    expect(template).to include('<i class="fas fa-eye-slash"></i>')
    expect(template).to include(I18n.t("custom.content_blocks.admin_empty_hint_title", locale: :de))
    expect(template).to include(ERB::Util.html_escape(description))
  end
end
