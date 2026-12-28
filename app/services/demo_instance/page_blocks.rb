# Writes the designed content blocks of a demo projekt page from db/demo_instance/blocks/<key>/:
# the numbered files (01-….html, 02-….html) become the blocks of the page in that order,
# sidebar.html the projekt information in the sidebar and phase.html the introduction above
# the phase. Without numbered files the page gets the fallback body as its only block.
#
# Placeholders, replaced on every run so the texts follow the moving phase dates:
#   {{demo_phase_link}}                   link to the phase tab of the page
#   {{demo_phase_start}}, {{demo_phase_end}} dates of the phase
#   {{demo_image:file.jpg}}               an image of db/demo_instance/images, uploaded once to
#                                         the file manager of the projekt
#   {{demo_projekt_url:key}}              the page of another demo projekt (key as in content.yml),
#                                         only where the seeder passes the links
#
# Everything written here carries the class demo-instance-content on its outer element. A
# sidebar or phase introduction is only written when it is empty or carries that class, so a
# text written in the studio stays.
class DemoInstance::PageBlocks
  MARKER = "demo-instance-content".freeze
  PLACEHOLDER = /\{\{demo_(phase_link|phase_start|phase_end|image:[\w.-]+|projekt_url:\w+)\}\}/
  DATE_FORMAT = "%d.%m.%Y".freeze

  attr_reader :projekt, :phase, :dir, :fallback_body, :user, :links

  def self.call(...)
    new(...).call
  end

  def initialize(projekt:, key:, user:, phase: nil, fallback_body: nil, links: {})
    @projekt = projekt
    @phase = phase
    @dir = DemoInstance::CONTENT_DIR.join("blocks", key.to_s)
    @fallback_body = fallback_body
    @user = user
    @links = links
  end

  def call
    seed_main_blocks
    write_guarded("projekt_sidebar_#{projekt.id}", dir.join("sidebar.html"))
    write_guarded("projekt_footer_tab_explainer_#{phase.id}", dir.join("phase.html")) if phase
  end

  # A block outside the page's own list (sidebar, phase introduction), found the way the
  # views look it up: by name, key and locale, whatever projekt it belongs to.
  def write_guarded(key, file)
    return unless file.exist?

    block = SiteCustomization::ContentBlock.find_or_initialize_by(name: "custom", key: key, locale: locale)
    return unless block.body.blank? || block.body.include?(MARKER)

    block.body = html(file.read)
    block.save!
  end

  private

    def locale
      SiteCustomization::ContentBlock.canonical_locale.to_s
    end

    def seed_main_blocks
      files = dir.exist? ? dir.glob("[0-9][0-9]-*.html").sort : []
      bodies = files.map { |file| html(file.read) }
      bodies = ["<div class=\"#{MARKER}\">#{fallback_body}</div>"] if bodies.empty? && fallback_body.present?

      keys = bodies.each_with_index.map do |body, index|
        key = "demo_instance_#{projekt.id}_#{format("%02d", index + 1)}"
        block = projekt.content_blocks.find_or_initialize_by(key: key)
        block.assign_attributes(name: "custom", locale: locale, position: index + 1, body: body)
        block.save!
        key
      end

      own = "#{ActiveRecord::Base.sanitize_sql_like("demo_instance_#{projekt.id}_")}%"
      projekt.content_blocks.where("key LIKE ?", own).where.not(key: keys).destroy_all
    end

    def html(source)
      text = source.gsub(/<!--.*?-->/m, "").gsub(PLACEHOLDER) { replacement(Regexp.last_match(1)) }
      fragment = Nokogiri::HTML::DocumentFragment.parse(text.strip)
      outer = fragment.element_children.first
      outer["class"] = [outer["class"], MARKER].compact.join(" ") if outer
      AdminWYSIWYGSanitizer.new.sanitize(fragment.to_html)
    end

    def replacement(name)
      case name
      when "phase_link" then phase ? "?projekt_phase_id=#{phase.id}#projekt-footer" : "#"
      when "phase_start" then phase&.start_date&.strftime(DATE_FORMAT).to_s
      when "phase_end" then phase&.end_date&.strftime(DATE_FORMAT).to_s
      when /\Aprojekt_url:/ then links.fetch(name.delete_prefix("projekt_url:"), "#")
      else image_url(name.delete_prefix("image:"))
      end
    end

    def image_url(filename)
      image = AdminImage.find_by(projekt: projekt, data_file_name: filename)
      return image.url_content if image&.storage_data&.attached?

      path = DemoInstance::CONTENT_DIR.join("images", filename)
      image ||= AdminImage.new(projekt: projekt, user: user)
      File.open(path, "rb") do |file|
        upload = ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: filename,
                                                         type: "image/jpeg")
        image.attach_processed_upload(upload)
        image.save!
      end
      image.url_content
    end
end
