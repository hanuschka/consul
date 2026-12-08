require "rails_helper"

describe "machine_translation cleanup tasks" do
  let(:locale) { MachineTranslation.translatable_locales.first }

  def store(key, value)
    content = I18nContent.find_or_create_by!(key: key)
    Globalize.with_locale(locale) { content.update!(value: value) }
    content.translations.find_by!(locale: locale).id
  end

  before { MachineTranslation::ChromeStore.reset! }
  after { MachineTranslation::ChromeStore.reset! }

  describe "machine_translation:setting_cleanup" do
    let(:task) { Rake::Task["machine_translation:setting_cleanup"] }
    let(:setting_key) { "extended_option.general.title" }

    before do
      task.reenable
      set_setting(setting_key, "Beteiligung der Stadt")
    end

    it "deletes stored setting translations whose source value has changed and keeps the current ones" do
      current_key = MachineTranslation::SettingText.content_key_for(setting_key, "Beteiligung der Stadt")
      stale_key = MachineTranslation::SettingText.content_key_for(setting_key, "Ein früherer Titel")
      store(current_key, "Participation de la ville")
      store(stale_key, "Un ancien titre")

      expect { task.invoke }.to output("  deleted 1 orphaned setting translations\n").to_stdout

      expect(I18nContent.where(key: stale_key)).to be_empty
      expect(I18nContent.where(key: current_key)).to exist
    end

    it "leaves translations outside the setting namespace alone" do
      other = I18nContent.find_or_create_by!(key: "custom.spec_unrelated_text")

      expect { task.invoke }.to output("  deleted 0 orphaned setting translations\n").to_stdout

      expect(I18nContent.exists?(other.id)).to be true
    end
  end

  describe "machine_translation:chrome_cleanup" do
    let(:task) { Rake::Task["machine_translation:chrome_cleanup"] }

    before { task.reenable }

    it "deletes stored UI translations that use a placeholder the source text no longer has" do
      stale = store("mailers.user_verification_failed.b2_item1", "Relancez votre vérification : %{link}")
      current = store("mailers.reply.text", "Voir la réponse : %{comment_url}")

      expect { task.invoke }.to output(/deleted \d+ stale UI translations/).to_stdout

      translations = I18nContent.translation_class
      expect(translations.exists?(stale)).to be false
      expect(translations.exists?(current)).to be true
    end

    it "keeps translations that have no source text" do
      orphan = store("custom.spec_no_source_text", "Bonjour %{name}")

      expect { task.invoke }.to output(/deleted \d+ stale UI translations/).to_stdout

      expect(I18nContent.translation_class.exists?(orphan)).to be true
    end
  end
end
