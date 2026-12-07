require "rails_helper"

describe Projekts::Exporting::StoredFileRewriter do
  def rewrite(html)
    Nokogiri::HTML::DocumentFragment.parse(described_class.call(html))
  end

  describe "pictures" do
    it "replaces a stored picture with a placeholder of its own size and drops the responsive set" do
      image = rewrite('<img src="/rails/active_storage/blobs/abc/plan.png" width="300" height="200" ' \
                      'srcset="/rails/active_storage/blobs/abc/plan-2x.png 2x" sizes="50vw">').at_css("img")

      expect(image["src"]).to eq "https://placehold.co/300x200"
      expect(image["srcset"]).to be_nil
      expect(image["sizes"]).to be_nil
    end

    it "replaces a remote picture too" do
      image = rewrite('<img src="https://example.org/foto.jpg">').at_css("img")

      expect(image["src"]).to eq "https://placehold.co/1200x500"
    end

    it "reads the size from the inline style when there are no attributes" do
      image = rewrite('<img src="/uploads/foto.jpg" style="width: 640px; height: 360px">').at_css("img")

      expect(image["src"]).to eq "https://placehold.co/640x360"
    end

    it "replaces lazy-loading addresses as well" do
      image = rewrite('<img src="/uploads/a.jpg" data-src="/uploads/a.jpg">').at_css("img")

      expect(image["data-src"]).to eq "https://placehold.co/1200x500"
    end

    it "replaces a picture used as a background" do
      block = rewrite(%(<div style="background-image: url('/uploads/header.jpg')">x</div>)).at_css("div")

      expect(block["style"]).to eq "background-image: url('https://placehold.co/1200x500')"
    end
  end

  describe "players and embeds" do
    it "removes a stored video file and turns its poster into a placeholder" do
      video = rewrite('<video poster="/uploads/still.jpg" width="640" height="360">' \
                      '<source src="/rails/active_storage/blobs/abc/film.mp4"></video>').at_css("video")

      expect(video["poster"]).to eq "https://placehold.co/640x360"
      expect(video.at_css("source")["src"]).to be_nil
    end

    it "removes a frame that shows a stored file" do
      frame = rewrite('<iframe src="/system/documents/plan.pdf"></iframe>').at_css("iframe")

      expect(frame["src"]).to be_nil
    end

    it "keeps an embed from another site" do
      frame = rewrite('<iframe src="https://www.youtube-nocookie.com/embed/abc"></iframe>').at_css("iframe")

      expect(frame["src"]).to eq "https://www.youtube-nocookie.com/embed/abc"
    end
  end

  describe "links" do
    it "makes a link to a stored file inert" do
      link = rewrite('<a href="/rails/active_storage/blobs/abc/plan.pdf" target="_blank">Plan</a>').at_css("a")

      expect(link["href"]).to be_nil
      expect(link["target"]).to be_nil
      expect(link.text).to eq "Plan"
    end

    it "keeps links to other sites and to pages of the source instance" do
      html = rewrite('<a href="https://example.org">Extern</a><a href="/projekts/radweg">Seite</a>')

      expect(html.css("a").map { |link| link["href"] }).to eq ["https://example.org", "/projekts/radweg"]
    end
  end

  it "leaves text without pictures, embeds or links untouched" do
    expect(described_class.call("<p>Worum es geht</p>")).to eq "<p>Worum es geht</p>"
  end
end
