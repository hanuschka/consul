require "rails_helper"

describe DemoInstance::PageBlocks do
  let(:projekt) { create(:projekt) }
  let(:phase) do
    create(:proposal_phase, projekt: projekt,
                            start_date: Date.new(2026, 3, 2), end_date: Date.new(2026, 5, 31))
  end
  let(:user) { create(:administrator).user }
  let(:content_dir) { Pathname(Dir.mktmpdir) }
  let(:dir) { content_dir.join("blocks", "sample") }

  before do
    stub_const("DemoInstance::CONTENT_DIR", content_dir)
    dir.mkpath
  end

  after { FileUtils.remove_entry(content_dir) }

  def write(name, html)
    dir.join(name).dirname.mkpath
    File.write(dir.join(name), html)
  end

  def seed(**options)
    DemoInstance::PageBlocks.call(projekt: projekt, key: "sample", user: user, phase: phase, **options)
  end

  def custom_block(key)
    SiteCustomization::ContentBlock.find_by(name: "custom", key: key)
  end

  it "writes the numbered files as the blocks of the page, in order, with the placeholders filled" do
    write("02-second.html", '<div class="box"><p>Bis {{demo_phase_end}}</p></div>')
    write("01-first.html", "<!-- note for the editor -->\n" \
                           '<div><a href="{{demo_phase_link}}">Ab {{demo_phase_start}}</a>' \
                           '<a href="{{demo_projekt_url:other}}">Mehr</a></div>')

    seed(links: { "other" => "/other-projekt" })

    blocks = projekt.content_blocks.order(:position)
    expect(blocks.map(&:position)).to eq [1, 2]
    expect(blocks.first.body).to include("?projekt_phase_id=#{phase.id}#projekt-footer")
    expect(blocks.first.body).to include("Ab 02.03.2026", "/other-projekt")
    expect(blocks.first.body).not_to include("note for the editor", "{{")
    expect(blocks.second.body).to include("Bis 31.05.2026", 'class="box demo-instance-content"')
  end

  it "removes its own blocks that are no longer in the folder and keeps the others" do
    write("01-first.html", "<div>Eins</div>")
    write("02-second.html", "<div>Zwei</div>")
    seed
    other = projekt.content_blocks.create!(name: "custom", key: "studio_block", locale: "de",
                                           body: "<p>Eigen</p>")

    File.delete(dir.join("02-second.html"))
    seed

    expect(projekt.content_blocks.reload.map(&:key))
      .to match_array ["demo_instance_#{projekt.id}_01", other.key]
  end

  it "falls back to the body of content.yml when the folder has no blocks" do
    seed(fallback_body: "<p>Kurztext</p>")

    expect(projekt.content_blocks.sole.body).to include("Kurztext", "demo-instance-content")
  end

  it "writes sidebar and phase introduction, but leaves a text written in the studio" do
    write("sidebar.html", "<div>Seitenleiste</div>")
    write("phase.html", "<div>Einleitung</div>")
    SiteCustomization::ContentBlock.create!(name: "custom", key: "projekt_footer_tab_explainer_#{phase.id}",
                                            locale: SiteCustomization::ContentBlock.canonical_locale,
                                            body: "<p>Aus dem Studio</p>")

    seed

    expect(custom_block("projekt_sidebar_#{projekt.id}").body).to include("Seitenleiste")
    expect(custom_block("projekt_footer_tab_explainer_#{phase.id}").body).to eq "<p>Aus dem Studio</p>"
  end

  it "uploads an image once and links its file" do
    content_dir.join("images").mkpath
    FileUtils.cp(Rails.root.join("spec/fixtures/files/clippy.jpg"), content_dir.join("images", "bild.jpg"))
    write("01-image.html", '<div><img src="{{demo_image:bild.jpg}}" alt="Bild"></div>')

    2.times { seed }

    image = AdminImage.find_by!(projekt: projekt, data_file_name: "bild.jpg")
    expect(AdminImage.where(projekt: projekt).count).to eq 1
    expect(projekt.content_blocks.sole.body).to include(CGI.escapeHTML(image.url_content))
  end
end
