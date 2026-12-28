# The demo instance (demo.demokratie.today) is shown to prospects. DemoInstance::Seeder builds
# its sample content, DemoInstance::Resetter returns it to that state every night.
#
# Both only ever run on the demo: they check the instance's own address (Setting "url") before
# they touch anything. Only on a developer's machine (development, test) can a run be forced
# (DEMO_INSTANCE_FORCE=1) to try it on a local copy; staging and production servers never allow it.
module DemoInstance
  HOST = "demo.demokratie.today".freeze
  CONTENT_DIR = Rails.root.join("db", "demo_instance")

  # When the demo was last built. Records created later are what visitors added, and the
  # nightly reset removes them. Kept in a content block and not in a Setting, because a
  # deploy removes Settings without a default (settings:destroy_obsolete).
  BASELINE_KEY = "demo_instance_baseline".freeze

  class Error < StandardError; end
  class NotDemoInstance < Error; end

  def self.instance?
    URI.parse(Setting["url"].to_s).host == HOST
  rescue URI::InvalidURIError
    false
  end

  def self.ensure_instance!(force: false)
    return if instance?
    return if force && (Rails.env.development? || Rails.env.test?)

    raise NotDemoInstance,
          "Not the demo instance (Setting url is #{Setting["url"].inspect}, expected #{HOST})"
  end

  def self.content
    YAML.safe_load_file(CONTENT_DIR.join("content.yml"))
  end

  def self.baseline_at
    value = I18n.with_locale(:de) { baseline_block&.body.to_s.strip }
    Time.zone.parse(value) if value.present?
  end

  def self.baseline_at=(time)
    block = baseline_block ||
            SiteCustomization::ContentBlock.new(key: BASELINE_KEY, name: "custom", locale: "de")
    I18n.with_locale(:de) do
      block.body = time.utc.iso8601(6)
      block.save!
    end
  end

  def self.baseline_block
    SiteCustomization::ContentBlock.find_by(key: BASELINE_KEY, name: "custom", locale: "de")
  end
end
