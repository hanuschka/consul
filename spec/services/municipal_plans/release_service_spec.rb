require "rails_helper"

describe MunicipalPlans::ReleaseService do
  let(:officer) { create(:municipal_plan_officer) }
  let(:district) { create(:registered_address_district) }
  let(:topic) { create(:municipal_plan_topic) }

  describe "the first publication" do
    let(:plan) { create(:municipal_plan, responsible: officer) }

    it "publishes the Entwurf itself and starts the 1 series" do
      plan.update!(submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(plan)

      expect(plan.reload).to be_published
      expect(plan.version).to eq("1.0")
      expect(plan.submitted_at).to be_nil
    end
  end

  describe "a later change" do
    let(:plan) do
      create(:municipal_plan, :published, responsible: officer,
                                          short_description: "Alte Fassung")
    end
    let(:copy) { MunicipalPlans::WorkingCopyService.call(plan) }

    before { plan.update_columns(version: "1.0", content_updated_at: Date.current - 10.days) }

    it "moves the new text onto the released Vorhaben" do
      copy.update!(short_description: "Neue Fassung", submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.short_description).to eq("Neue Fassung")
    end

    it "advances Versionsnummer and Aktualisierungsdatum" do
      copy.update!(short_description: "Neue Fassung", submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.version).to eq("1.1")
      expect(plan.content_updated_at).to eq(Date.current)
    end

    it "keeps the id of the released Vorhaben and removes the copy" do
      copy.update!(short_description: "Neue Fassung", submitted_at: Time.current)
      copy_id = copy.id

      released = MunicipalPlans::ReleaseService.call(copy)

      expect(released.id).to eq(plan.id)
      expect(MunicipalPlan.where(id: copy_id)).to be_empty
      expect(plan.reload.working_copy).to be_nil
    end

    it "advances the version when only the Ortsteile changed" do
      copy.district_ids = [district.id]
      copy.update!(submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.district_ids).to match_array([district.id])
      expect(plan.version).to eq("1.1")
      expect(plan.content_updated_at).to eq(Date.current)
    end

    it "switches the released Vorhaben to the whole city and drops its Ortsteile" do
      copy.district_ids = []
      copy.update!(city_wide: true, submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload).to be_city_wide
      expect(plan.district_ids).to be_empty
      expect(plan).to be_valid
    end

    it "moves a new Verfahrensschritt onto the released Vorhaben" do
      step = create(:municipal_plan_procedure_step)
      copy.update!(procedure_step: step, submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.procedure_step).to eq(step)
      expect(plan.version).to eq("1.1")
    end

    it "carries Themen, Links and the Kartenposition over" do
      copy.topic_ids = [topic.id]
      copy.links.create!(title: "Rahmenplan", url: "https://example.org", given_order: 1)
      copy.map_location.update!(latitude: 50.9, longitude: 11.6)
      copy.update!(submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.topic_ids).to match_array([topic.id])
      expect(plan.links.map(&:title)).to eq(["Rahmenplan"])
      expect(plan.map_location.latitude).to eq(50.9)
    end

    it "keeps the order of the links set in the working copy" do
      { "Zweiter" => 2, "Erster" => 1, "Dritter" => 3 }.each do |title, position|
        copy.links.create!(title: title, url: "https://example.org/#{title}", given_order: position)
      end
      copy.update!(submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.links.map(&:title)).to eq(%w[Erster Zweiter Dritter])
      expect(plan.links.map(&:given_order)).to eq([1, 2, 3])
    end

    describe "the picture" do
      def picture(owner, file: "clippy.jpg", credits: nil)
        image = owner.build_image(user: officer.user, credits: credits)
        image.attachment.attach(io: file_fixture(file).open, filename: file)
        image.save!(validate: false)
        image
      end

      it "moves a new picture onto the released Vorhaben and advances the version" do
        picture(copy, credits: "Foto: Stadt Jena").update!(ai_generated: true)
        copy.reload.update!(submitted_at: Time.current)

        MunicipalPlans::ReleaseService.call(copy)

        expect(plan.reload.image.credits).to eq("Foto: Stadt Jena")
        expect(plan.image).to be_ai_generated
        expect(plan.image.attachment).to be_attached
        expect(plan.version).to eq("1.1")
        expect(plan.content_updated_at).to eq(Date.current)
      end

      it "swaps the picture of the released Vorhaben for the one of the copy" do
        old = picture(plan)
        plan.reload
        picture(copy, file: "clippy.png")
        copy.reload.update!(submitted_at: Time.current)

        MunicipalPlans::ReleaseService.call(copy)

        expect(plan.reload.image.attachment.filename.to_s).to eq("clippy.png")
        expect(Image.where(id: old.id)).to be_empty
        expect(plan.version).to eq("1.1")
      end

      it "takes the picture away when the copy dropped it" do
        picture(plan)
        plan.reload
        copy.image.destroy!
        copy.reload.update!(submitted_at: Time.current)

        MunicipalPlans::ReleaseService.call(copy)

        expect(plan.reload.image).to be_nil
        expect(plan.version).to eq("1.1")
      end

      it "keeps an untouched picture, and its stored file when the copy goes" do
        image = picture(plan)
        plan.reload
        blob_id = image.attachment.blob.id
        copy.update!(short_description: "Neue Fassung", submitted_at: Time.current)

        MunicipalPlans::ReleaseService.call(copy)

        expect(plan.reload.image.id).to eq(image.id)
        expect(ActiveStorage::Blob.where(id: blob_id)).to exist
        expect(Image.where(imageable_type: "MunicipalPlan").count).to eq(1)
      end

      it "leaves the version alone when the picture is all the copy carries and it is the same" do
        picture(plan)
        plan.reload
        copy.update!(submitted_at: Time.current)

        MunicipalPlans::ReleaseService.call(copy)

        expect(plan.reload.version).to eq("1.0")
      end
    end

    it "keeps an archived Vorhaben archived" do
      plan.update!(status: "archived")
      copy.update!(short_description: "Neue Fassung", submitted_at: Time.current)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.status).to eq("archived")
      expect(plan.short_description).to eq("Neue Fassung")
      expect(plan.version).to eq("1.1")
    end

    it "keeps an Archivdatum set on the released Vorhaben while the copy was open" do
      plan.update!(archive_on: Date.current + 30.days)
      copy.update!(short_description: "Neue Fassung", submitted_at: Time.current)
      plan.update!(archive_on: Date.current + 60.days)

      MunicipalPlans::ReleaseService.call(copy)

      expect(plan.reload.archive_on).to eq(Date.current + 60.days)
    end

    it "leaves the released text alone until it is released" do
      copy.update!(short_description: "Neue Fassung", submitted_at: Time.current)

      expect(plan.reload.short_description).to eq("Alte Fassung")
      expect(plan.content_updated_at).to eq(Date.current - 10.days)
    end
  end

  describe "the change log" do
    let(:admin) { create(:administrator).user }

    def audited_fields(plan)
      plan.own_and_associated_audits.where(action: "update").flat_map do |audit|
        audit.audited_changes.keys.map { |field| [field, audit.user] }
      end
    end

    it "records the first publication as a release by the administrator" do
      plan = create(:municipal_plan, responsible: officer)
      plan.update!(submitted_at: Time.current)

      Audited.audit_class.as_user(admin) { MunicipalPlans::ReleaseService.call(plan) }

      expect(audited_fields(plan.reload)).to include(["released_at", admin])
      expect(plan.released_at).to be_present
    end

    describe "a later change" do
      let!(:plan) do
        create(:municipal_plan, :published, responsible: officer, short_description: "Alte Fassung",
                                            contact_name: "Alt")
      end
      let!(:copy) { MunicipalPlans::WorkingCopyService.call(plan) }

      before do
        Audited.audit_class.as_user(officer.user) do
          copy.update!(short_description: "Neue Fassung", contact_name: "Neu")
          copy.update!(submitted_at: Time.current)
        end

        Audited.audit_class.as_user(admin) { MunicipalPlans::ReleaseService.call(copy) }
      end

      it "names the author of each change, once" do
        fields = audited_fields(plan.reload)

        expect(fields.count(["short_description", officer.user])).to eq(1)
        expect(fields.count(["contact_name", officer.user])).to eq(1)
        expect(fields.map(&:first).count("short_description")).to eq(1)
        expect(fields.map(&:first).count("contact_name")).to eq(1)
      end

      it "adds one release entry by the administrator" do
        release_audits = plan.reload.own_and_associated_audits.where(action: "update")
                             .select { |audit| audit.audited_changes.key?("released_at") }

        expect(release_audits.size).to eq(1)
        expect(release_audits.first.user).to eq(admin)
        expect(release_audits.first.audited_changes.keys).to eq(["released_at"])
      end

      it "leaves the copy's creation and removal out of the log" do
        expect(plan.reload.own_and_associated_audits.where(action: %w[create destroy]).map(&:associated_id)
                   .compact.uniq).to eq([plan.id])
        expect(plan.own_and_associated_audits.where(action: "create", auditable_type: "MunicipalPlan").count)
          .to eq(1)
      end
    end
  end
end
