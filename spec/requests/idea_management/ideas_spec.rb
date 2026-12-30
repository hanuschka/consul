require "rails_helper"

describe "Idea management ideas", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  it "leaves the answer field empty when only another language has an answer" do
    idea = create(:idea)
    Globalize.with_locale(:de) do
      idea.update!(title: "Bänke", description: "Im Park", official_answer: "<p>Wird gebaut</p>")
    end
    login_as(create(:administrator).user)

    get idea_management_idea_path(idea)

    field = Nokogiri::HTML(response.body).at_css(".translatable-fields textarea[name$='[official_answer]']")
    expect(field.text.strip).to eq ""
  end
end
