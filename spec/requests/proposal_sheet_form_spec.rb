require "rails_helper"

describe "Proposal sheet form", type: :request do
  let(:user) { create(:user) }

  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end

  let(:invalid_params) do
    {
      proposal: {
        projekt_phase_id: projekt_phase.id,
        resource_terms: "0",
        translations_attributes: {
          "0" => {
            locale: I18n.default_locale,
            title: "",
            description: "Damit man sich auf dem Weg ausruhen kann."
          }
        }
      }
    }
  end

  def sheet_text(key, **options)
    I18n.t("custom.user_resources.sheet.#{key}", **options)
  end

  def form
    Capybara.string(response.body).find("main.user-resources-form.-sheet")
  end

  def switch_on(feature)
    projekt_phase.settings.find_or_initialize_by(key: "feature.#{feature}").update!(value: "active")
  end

  before do
    InvisibleCaptcha.timestamp_enabled = false
    login_as(user)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  describe "new" do
    it "shows the checklist and the preview tile next to the sheet" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css("aside.dt-sheet-side .dt-checklist", text: sheet_text("checklist.items.title"))
      expect(form).to have_css("aside.dt-sheet-side li.resource-item.proposal-list-item")
      expect(form).to have_css("#sheet_field_title[data-sheet-field='title']")
      expect(form).not_to have_css(".dt-error-text")
      expect(form).to have_css("input.js-user-resource-submit[value='#{I18n.t("custom.user_resources.form.submit_button")}']")
      expect(form).to have_css(".dt-checklist .dt-checklist-title", exact_text: sheet_text("checklist.title"))
      expect(response.body).to include("<title>#{I18n.t("proposals.new.start_new")}")
    end

    it "names the project in the back link when the form was opened from a project" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id, origin: "projekt")

      expect(form).to have_css("a.back.dt-back-link",
                               text: sheet_text("back_to_projekt", name: projekt_phase.projekt.name))
    end

    it "names the project in the back link wherever the way back ends on its page" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      link = form.find("a.back.dt-back-link",
                       text: sheet_text("back_to_projekt", name: projekt_phase.projekt.name))

      expect(link[:href]).to start_with(page_path(projekt_phase.projekt.page.slug))
    end

    it "offers the image field with its own wording for the AI switch" do
      switch_on("form.allow_attached_image")

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".js-sheet-image-drop button.dt-upload-button",
                               text: sheet_text("image_button"))
      expect(form).to have_css(".dt-image-card custom-switch[label='#{sheet_text("image_ai_label")}']")
      expect(form).not_to have_css(".banner-editor-image-attachment.dt-has-image")
    end

    it "shows a placeholder in the description only when the phase defines one" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css("textarea.js-sheet-description")
      expect(form).not_to have_css("textarea.js-sheet-description[placeholder]")

      projekt_phase.update!(resource_form_description_placeholder: "Describe the place")
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css("textarea.js-sheet-description[placeholder='Describe the place']")
    end

    it "shows the description counter with the limit of the phase" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".js-sheet-description-counter[data-max='6000']", exact_text: "0 / 6000")

      projekt_phase.settings.find_or_initialize_by(key: "option.form.description_max_length")
                   .update!(value: "500")
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".js-sheet-description-counter[data-max='500']", exact_text: "0 / 500")
    end

    it "keeps the documents, the button for one more and the limits in one line" do
      switch_on("form.allow_attached_documents")

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".js-sheet-documents-drop .dt-upload-text #nested-documents")
      expect(form).not_to have_css(".dt-field-documents.dt-documents-full")
      expect(form).to have_css(".dt-documents-line .js-sheet-documents-drop a#new_document_link",
                               text: sheet_text("documents_button"))
      expect(form).not_to have_css(".dt-field-documents.dt-has-documents")
      expect(form).to have_css(".dt-field-documents[data-upload-failed-text*='%{name}']")
      max_reached = sheet_text("documents_max_reached", count: Proposal.max_documents_allowed)

      expect(form).to have_css("#max-documents-notice.hide", text: max_reached)
    end

    it "holds a place for the labels in the preview tile when the phase asks for labels" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).not_to have_css(".js-sheet-preview-labels", visible: :all)

      switch_on("form.labels")
      ProjektLabel.create!(projekt_phase: projekt_phase, name: "Parks", icon: "tree")
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".dt-preview .resource-item--body " \
                               ".resource-item--topics.js-sheet-preview-labels[hidden] .resource-topics",
                               visible: :all)
      expect(form).not_to have_css(".dt-preview .resource-item--image-overlay-item", visible: :all)
    end
  end

  describe "create with an empty title and without consent" do
    it "shows the message at both fields instead of a summary" do
      expect { post proposals_path, params: invalid_params }.not_to change(Proposal, :count)

      expect(form).to have_css("#sheet_error_title", text: sheet_text("errors.title_blank"))
      expect(form).to have_css("#sheet_error_terms", text: sheet_text("errors.terms_accepted"))
      expect(form).to have_css(".dt-error-text", count: 2)
      expect(form).not_to have_css(".callout.alert")
    end

    it "answers the request of the similarity check with one message per field" do
      post proposals_path, params: invalid_params, headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to include(
        "status" => "invalid",
        "field_errors" => {
          "title" => sheet_text("errors.title_blank"),
          "terms" => sheet_text("errors.terms_accepted")
        }
      )
      expect(response.parsed_body["errors_html"]).to be_present
    end
  end

  describe "edit" do
    it "shows the image card with the stored credit" do
      switch_on("form.allow_attached_image")
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase)
      image = proposal.build_image(user: user, credits: "Photo: City of Sample Town")
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)

      get edit_proposal_path(proposal)

      expect(form).to have_css(".banner-editor-image-attachment.dt-has-image .dt-image-name",
                               text: "clippy.jpg")
      expect(form).to have_css("label[for='proposal_image_attributes_credits']",
                               text: sheet_text("image_credits_label"))
      expect(form).to have_css("input#proposal_image_attributes_credits[value='Photo: City of Sample Town']")
      expect(form).not_to have_css("#sheet_field_terms")
    end

    it "counts the stored description the way it is measured on save" do
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase,
                                   description: "<p>Two benches</p><p>Tom &amp; Anna</p>")

      get edit_proposal_path(proposal)

      expect(form).to have_css(".js-sheet-description-counter", exact_text: "22 / 6000")
    end

    it "speaks of saving and leads back to the entry" do
      projekt_phase.update!(resource_form_title: "Your idea for the park",
                            resource_form_intro: "<p>Send in your idea.</p>")
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase)

      get edit_proposal_path(proposal)

      expect(form).to have_css("h1.user-resources-form--title", text: /\A\s*#{sheet_text("edit.title")}\s*\z/)
      expect(form).not_to have_css(".user-resources-form--description")
      expect(form).not_to have_content("Send in your idea.")
      expect(form).to have_css("a.back.dt-back-link[href='#{proposal_path(proposal)}']",
                               text: sheet_text("edit.back"))
      expect(form).to have_css("input.js-user-resource-submit[type='submit']" \
                               "[value='#{sheet_text("edit.submit_button")}']")
      expect(form).to have_css(".dt-checklist .dt-checklist-title", exact_text: sheet_text("edit.checklist.title"))
      expect(form).to have_css(".js-sheet-note", text: sheet_text("edit.checklist.note_open"))
      expect(form["data-sheet-texts"]).to include(sheet_text("edit.checklist.note_complete"))
      expect(form["data-sheet-texts"]).not_to include(sheet_text("checklist.note_complete"))
      expect(response.body).to include("<title>#{sheet_text("edit.title")}: #{proposal.title}")
    end

    it "names the author in the preview tile, not the one who edits" do
      author = create(:user, official_level: 1)
      user.update!(official_level: 1)
      proposal = create(:proposal, author: author, projekt_phase: projekt_phase)

      get edit_proposal_path(proposal)

      expect(form).to have_css(".dt-preview .resource-item--author-full-name",
                               exact_text: author.name, visible: :all)
    end
  end

  describe "replacing the image on the edit page" do
    let(:proposal) { create(:proposal, author: user, projekt_phase: projekt_phase) }

    let!(:image) do
      proposal.build_image(user: user, credits: "Photo: City of Sample Town").tap do |stored|
        stored.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
        stored.save!(validate: false)
      end
    end

    def upload_another_image
      post direct_uploads_path, params: {
        attachment: fixture_file_upload("clippy.png", "image/png"),
        direct_upload: { resource_type: "Proposal", resource_id: proposal.id, resource_relation: "image" }
      }
    end

    before { switch_on("form.allow_attached_image") }

    it "keeps the stored image as long as the form is not saved" do
      upload_another_image

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["cached_attachment"]).to be_present
      expect(Image.where(id: image.id)).to exist
      expect(proposal.reload.image.attachment.filename.to_s).to eq "clippy.jpg"
    end

    it "puts the uploaded image in place when the form is saved" do
      upload_another_image

      patch proposal_path(proposal), params: {
        proposal: {
          image_attributes: {
            id: image.id,
            user_id: user.id,
            cached_attachment: response.parsed_body["cached_attachment"],
            credits: "Photo: City of Sample Town"
          }
        }
      }

      expect(response).to redirect_to(proposal_path(proposal))
      expect(Image.where(imageable: proposal).count).to eq 1
      expect(proposal.reload.image.attachment.filename.to_s).to eq "clippy.png"
      expect(proposal.image.credits).to eq "Photo: City of Sample Town"
    end

    it "removes the stored image when the form is saved with its mark, whatever was uploaded in between" do
      upload_another_image

      patch proposal_path(proposal), params: {
        proposal: { image_attributes: { id: image.id, user_id: user.id, cached_attachment: "", _destroy: "1" } }
      }

      expect(response).to redirect_to(proposal_path(proposal))
      expect(proposal.reload.image).to be_nil
    end

    it "leaves the stored image alone when the form is saved with nothing but its own fields" do
      patch proposal_path(proposal), params: {
        proposal: {
          image_attributes: { id: image.id, user_id: user.id, cached_attachment: "", _destroy: "0",
                              credits: "Photo: Parks department" }
        }
      }

      expect(response).to redirect_to(proposal_path(proposal))
      expect(proposal.reload.image.attachment.filename.to_s).to eq "clippy.jpg"
      expect(proposal.image.credits).to eq "Photo: Parks department"
    end
  end

  describe "update" do
    let(:proposal) { create(:proposal, author: user, projekt_phase: projekt_phase) }

    def changes(title:)
      {
        proposal: {
          translations_attributes: {
            "0" => {
              id: proposal.translations.first.id,
              locale: I18n.default_locale,
              title: title,
              description: "So that there is a place to rest on the way."
            }
          }
        }
      }
    end

    it "saves the changes and leads back to the entry" do
      patch proposal_path(proposal), params: changes(title: "Benches along the river path")

      expect(proposal.reload.title).to eq "Benches along the river path"
      expect(response).to redirect_to(proposal_path(proposal))
      expect(flash[:notice]).to eq sheet_text("edit.saved")
    end

    it "shows the edit page again with what is wrong when the changes cannot be saved" do
      title = proposal.title

      patch proposal_path(proposal), params: changes(title: "")

      expect(response).to have_http_status(:ok)
      expect(form).to have_css("h1.user-resources-form--title", text: /\A\s*#{sheet_text("edit.title")}\s*\z/)
      expect(form).to have_css("#sheet_field_title .dt-error-text", text: sheet_text("errors.title_blank"))
      expect(form).to have_css("input.js-user-resource-submit[value='#{sheet_text("edit.submit_button")}']")
      expect(form).not_to have_css("#sheet_field_terms")
      expect(proposal.reload.title).to eq title
    end
  end

  describe "filing for somebody else" do
    let(:admin) { create(:administrator).user }

    def named(attributes)
      invalid_params.deep_merge(proposal: attributes)
    end

    it "is not offered to citizens" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).not_to have_css(".dt-behalf", visible: :all)
      expect(form).not_to have_css(".js-sheet-behalf-slot", visible: :all)
      expect(form).not_to have_css("[name='proposal[on_behalf_of]']", visible: :all)
    end

    context "as staff" do
      before { login_as(admin) }

      it "is one closed card below the checklist, with a place in the sheet for narrow windows" do
        get new_proposal_path(projekt_phase_id: projekt_phase.id)

        expect(form).to have_css("details.dt-behalf", count: 1)
        expect(form).to have_css(".js-sheet-side > .dt-checklist + details.dt-behalf:not([open])")
        expect(form).to have_css(".dt-behalf summary",
                                 text: I18n.t("custom.user_resources.form.on_behalf_of_card_title"))
        expect(form).to have_css(".js-sheet-behalf-summary[hidden]", visible: :all)
        expect(form).to have_css(".main-column .js-sheet-behalf-slot:empty", visible: :all)
      end

      it "gives every field a label and says who sees the card" do
        get new_proposal_path(projekt_phase_id: projekt_phase.id)

        card = form.find("details.dt-behalf")

        %w[on_behalf_of on_behalf_of_company_name on_behalf_of_email].each do |field|
          expect(card).to have_css("label.dt-label[for='proposal_#{field}']", visible: :all)
          expect(card).to have_css("input.dt-input#proposal_#{field}[name='proposal[#{field}]']", visible: :all)
        end
        expect(card).to have_css("label[for='proposal_on_behalf_of']",
                                 exact_text: I18n.t("custom.on_behalf_of_account.name.label"), visible: :all)
        expect(card).to have_css(".dt-behalf-badge", text: I18n.t("custom.on_behalf_of_account.badge"),
                                                     visible: :all)
        expect(card).to have_css("input#proposal_on_behalf_of[aria-describedby='sheet_behalf_intro']",
                                 visible: :all)
        expect(card).to have_css("input#proposal_on_behalf_of_email[aria-describedby='sheet_behalf_email_hint']",
                                 visible: :all)
        expect(card).not_to have_css(".dt-error-text", visible: :all)
      end

      it "comes back open, with the name in its head and on the preview tile" do
        post proposals_path, params: named(on_behalf_of: "Maria Muster")

        expect(form).to have_css("details.dt-behalf[open] input#proposal_on_behalf_of[value='Maria Muster']")
        expect(form).to have_css(".js-sheet-behalf-summary:not([hidden])", exact_text: "Maria Muster")
        expect(form).to have_css(".dt-preview .js-sheet-preview-author[data-own='#{admin.name}']",
                                 exact_text: "Maria Muster", visible: :all)
        expect(form).to have_css(".dt-preview .js-sheet-preview-initial[data-own='#{admin.first_letter_of_name}']",
                                 exact_text: "M", visible: :all)
      end

      it "shows what is wrong with the address at its field" do
        post proposals_path, params: named(on_behalf_of: "Maria Muster", on_behalf_of_email: "maria")

        card = form.find("details.dt-behalf[open]")

        expect(card).to have_css("input#proposal_on_behalf_of_email.dt-invalid[value='maria'][aria-invalid='true']" \
                                 "[aria-describedby='sheet_behalf_email_error sheet_behalf_email_hint']")
        expect(card).to have_css("#sheet_behalf_email_error.dt-error-text",
                                 text: Proposal.human_attribute_name(:on_behalf_of_email))
      end

      it "stays open on the edit page of a contribution that names somebody" do
        proposal = create(:proposal, author: admin, projekt_phase: projekt_phase, on_behalf_of: "Maria Muster")

        get edit_proposal_path(proposal)

        expect(form).to have_css("details.dt-behalf[open] .js-sheet-behalf-summary", exact_text: "Maria Muster")
        expect(form).to have_css(".dt-preview .js-sheet-preview-author", exact_text: "Maria Muster", visible: :all)
      end

      it "stores the name with the contribution" do
        proposal = create(:proposal, author: admin, projekt_phase: projekt_phase)

        patch proposal_path(proposal), params: { proposal: { on_behalf_of: "Maria Muster" } }

        expect(response).to redirect_to(proposal_path(proposal))
        expect(proposal.reload.on_behalf_of).to eq "Maria Muster"
        expect(proposal.author_name).to eq "Maria Muster"
      end
    end
  end

  describe "settings of the phase" do
    it "shows no author in the preview tile when the phase keeps its authors anonymous" do
      switch_on("form.anonimize_authors")

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".dt-preview li.resource-item", visible: :all)
      expect(form).not_to have_css(".dt-preview .resource-item--author", visible: :all)
    end

    it "names a guest as guest in the preview tile, never by the key of the session" do
      guest = create(:user, guest: true, username: "guest_b3cb7d55-73d1-4beb-a2ca-4b896d2600aa")
      projekt_phase.update!(user_status: "guest")
      login_as(guest)

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      guest_name = User.human_attribute_name(:guest)
      preview = form.find(".dt-preview", visible: :all)
      expect(preview).to have_css(".js-sheet-preview-author[data-own='#{guest_name}']",
                                  exact_text: guest_name, visible: :all)
      expect(preview).to have_css(".js-sheet-preview-initial[data-own='G']", exact_text: "G", visible: :all)
      expect(preview.native.to_html).not_to include(guest.username)
    end

    it "shows the author in the preview tile otherwise" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".dt-preview .resource-item--author", visible: :all)
      expect(form).to have_css(".dt-preview .resource-item--author.-dated time[datetime='#{Date.current.iso8601}']",
                               visible: :all)
    end

    it "shows an intro of the phase that only holds a picture" do
      projekt_phase.update!(resource_form_intro: '<p><img src="/plan.png" alt="Lageplan"></p>')

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css(".user-resources-form--description img[alt='Lageplan']", visible: :all)
    end
  end

  describe "the video" do
    before { switch_on("form.enable_external_video") }

    def video_field
      form.find(".dt-field-video", visible: :all)
    end

    def changes(video_url)
      { proposal: { video_url: video_url } }
    end

    it "asks for the link inside a frame like the one of the documents" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).not_to have_css(".dt-field-video.dt-has-video", visible: :all)
      expect(video_field).to have_css(".dt-upload.dt-upload-field input.js-sheet-video-input[type='url']" \
                                      "[name='proposal[video_url]'][aria-describedby='sheet_video_hint']" \
                                      "[placeholder='#{sheet_text("video_placeholder")}']", visible: :all)
      expect(video_field).to have_css("label[for='proposal_video_url']", text: sheet_text("video_label"), visible: :all)
      expect(video_field).to have_css("#sheet_video_hint", text: sheet_text("video_hint"), visible: :all)
      expect(video_field).to have_css("button.dt-upload-button.js-sheet-video-add[type='button']",
                                      exact_text: sheet_text("video_button"), visible: :all)
      expect(video_field).to have_css("[role='status'].js-sheet-video-status", visible: :all)
    end

    it "leaves the field out when the phase takes no videos" do
      projekt_phase.settings.find_by(key: "feature.form.enable_external_video").update!(value: "")

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).not_to have_css(".dt-field-video", visible: :all)
    end

    it "hands the browser the patterns the model checks a link by" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      texts = JSON.parse(form["data-sheet-texts"])

      expect(texts["video"]["patterns"]).to eq("vimeo" => EmbedVideosHelper::VIMEO_REGEX.source,
                                               "youtube" => EmbedVideosHelper::YOUTUBE_REGEX.source)
      expect(texts["video"]["names"]).to eq("vimeo" => sheet_text("video_vimeo"),
                                            "youtube" => sheet_text("video_youtube"))
      expect(texts["errors"]["video_invalid"]).to eq sheet_text("errors.video_invalid")
    end

    it "shows a stored video as a chip with a link to watch it" do
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase,
                                   video_url: "https://www.youtube.com/watch?v=a1B2c3D4e5")

      get edit_proposal_path(proposal)

      expect(form).to have_css(".dt-field-video.dt-has-video", visible: :all)
      expect(video_field).to have_css(".dt-video-chip .js-sheet-video-provider",
                                      exact_text: sheet_text("video_youtube"), visible: :all)
      expect(video_field).to have_css(".dt-video-chip .js-sheet-video-link",
                                      exact_text: "youtube.com/watch?v=a1B2c3D4e5", visible: :all)
      expect(video_field).to have_css("button.js-sheet-video-remove[type='button']" \
                                      "[aria-label='#{sheet_text("video_remove")}']", visible: :all)
      expect(video_field).to have_css("a.js-sheet-video-watch[href='https://www.youtube.com/watch?v=a1B2c3D4e5']" \
                                      "[target='_blank'][rel='noopener']:not([hidden])",
                                      text: sheet_text("video_watch"), visible: :all)
      expect(video_field).to have_css("input.js-sheet-video-input[value='https://www.youtube.com/watch?v=a1B2c3D4e5']",
                                      visible: :all)
    end

    it "names Vimeo and completes a link that was stored without its beginning" do
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase, video_url: "vimeo.com/123456789")

      get edit_proposal_path(proposal)

      expect(video_field).to have_css(".js-sheet-video-provider", exact_text: sheet_text("video_vimeo"), visible: :all)
      expect(video_field).to have_css("a.js-sheet-video-watch[href='https://vimeo.com/123456789']", visible: :all)
    end

    it "offers no link to follow for an address that is no web address" do
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase)
      proposal.update_column(:video_url, "javascript:alert(1)//youtu.be/a1B2c3D4e5")

      get edit_proposal_path(proposal)

      expect(form).to have_css(".dt-field-video.dt-has-video", visible: :all)
      expect(video_field).to have_css("a.js-sheet-video-watch[hidden][href='#']", visible: :all)
      expect(video_field).not_to have_css("a[href^='javascript']", visible: :all)
    end

    it "saves a link that was sent with the form" do
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase)

      patch proposal_path(proposal), params: changes("https://youtu.be/a1B2c3D4e5")

      expect(response).to redirect_to(proposal_path(proposal))
      expect(proposal.reload.video_url).to eq "https://youtu.be/a1B2c3D4e5"
    end

    it "shows a link the server turned down the way it was typed, with what is wrong" do
      proposal = create(:proposal, author: user, projekt_phase: projekt_phase)

      patch proposal_path(proposal), params: changes("https://example.org/film")

      expect(response).to have_http_status(:ok)
      expect(form).not_to have_css(".dt-field-video.dt-has-video", visible: :all)
      expect(video_field).to have_css("input.js-sheet-video-input.dt-invalid[value='https://example.org/film']" \
                                      "[aria-invalid='true']", visible: :all)
      expect(video_field).to have_css(".dt-error-text", text: sheet_text("errors.video_invalid"), visible: :all)
      expect(video_field).to have_css("a.js-sheet-video-watch[hidden]", visible: :all)
      expect(proposal.reload.video_url).to be_blank
    end
  end

  describe "the editor of the description" do
    it "gives citizens the short toolbar" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css("#sheet_field_description.dt-editor-short textarea.html-area", visible: :all)
    end

    it "leaves the full editor to administrators while the setting grants it" do
      Setting["extended_feature.general.extended_editor_for_admins"] = "active"
      login_as(create(:administrator).user)

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css("#sheet_field_description textarea.html-area.extended-a", visible: :all)
      expect(form).not_to have_css("#sheet_field_description.dt-editor-short")
    end

    it "gives administrators the short toolbar once the setting is switched off" do
      Setting["extended_feature.general.extended_editor_for_admins"] = ""
      login_as(create(:administrator).user)

      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css("#sheet_field_description.dt-editor-short")
    end

    it "tells the editor the language of the page" do
      get new_proposal_path(projekt_phase_id: projekt_phase.id)

      expect(form).to have_css("textarea.js-sheet-description[data-editor-language='en']", visible: :all)

      get new_proposal_path(projekt_phase_id: projekt_phase.id, locale: "de")

      expect(form).to have_css("textarea.js-sheet-description[data-editor-language='de']", visible: :all)
    end
  end

  describe "the same sheet for ideas" do
    before { Setting["process.ideas"] = "active" }

    it "shows no description counter, because nothing limits the description of an idea" do
      get new_idea_path

      expect(form).to have_css("#sheet_field_description")
      expect(form).not_to have_css(".js-sheet-description-counter")
    end

    it "offers the categories as chips, one to choose and none chosen" do
      category = Idea::Category.create!(name: "Green spaces", color: "#2e7d32", icon: "tree")

      get new_idea_path

      selector = form.find("#idea_category_selector[role='radiogroup']")
      expect(selector).to have_css("input[type='hidden'][name='idea[idea_category_id]'][value='']", visible: :all)
      expect(selector).to have_css("input[type='radio'][name='idea[idea_category_id]'][value='#{category.id}']",
                                   visible: :all)
      expect(selector).not_to have_css("input[type='radio'][checked]", visible: :all)
      expect(selector).to have_css("label.projekt-label.js-map-change-feature-style[data-feature-color='#2e7d32']",
                                   text: "Green spaces")
      expect(selector).to have_css("label", count: 1)
      expect(form).not_to have_css("select.js-user-resource-select-category")
    end

    it "shows the preview as a tile of the idea list, which draws the place like every card" do
      get new_idea_path

      expect(form).to have_css(".js-sheet-preview li.resource-item.idea-list-item")
      expect(form).not_to have_css("[data-sheet-place]")
    end
  end
end
