require "rails_helper"

describe "Adm import chat of a finished import", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }

  before { login_as(admin) }

  def finished_import(warnings)
    create(:projekt_import, user: admin, status: "completed", projekt: projekt, warnings: warnings)
  end

  it "sends the admin to the projekt, carrying the import's warnings" do
    projekt_import = finished_import([{ "message" => "Das Titelbild fehlt." }])

    get adm_projekts_import_chat_path(projekt_import)

    expect(response).to redirect_to(projekt_path(projekt))
    expect(flash[:warning]).to include("<li>Das Titelbild fehlt.</li>")
  end

  it "points back to the chat when the list is too long to carry" do
    warnings = Array.new(30) { |index| { "message" => "Der Block „Abschnitt #{index}“ wurde nicht übernommen." } }
    projekt_import = finished_import(warnings)

    get adm_projekts_import_chat_path(projekt_import)

    expect(flash[:warning]).to include(adm_projekts_import_chat_path(projekt_import, stay_in_chat: 1))
  end
end
