require "rails_helper"

describe Masterportal::SvgSanitizer do
  def sanitize(body)
    Masterportal::SvgSanitizer.sanitize(
      %(<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" ) +
      %(xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape">#{body}</svg>)
    )
  end

  it "keeps the drawing and removes scripts, event handlers and embedded documents" do
    svg = sanitize(<<~SVG)
      <circle cx="12" cy="12" r="10" fill="#004a83" onload="alert(1)"/>
      <script>alert(1)</script>
      <svg:script xmlns:svg="http://www.w3.org/2000/svg">alert(2)</svg:script>
      <foreignObject><div xmlns="http://www.w3.org/1999/xhtml">x</div></foreignObject>
      <inkscape:grid inkscape:label="editor"/>
    SVG

    expect(svg).to include(%(<circle cx="12" cy="12" r="10" fill="#004a83"/>))
    expect(svg).not_to match(/script|onload|foreignObject|alert|inkscape:grid|inkscape:label/)
  end

  it "keeps local references and embedded raster images but no other links" do
    svg = sanitize(<<~SVG)
      <use href="#shape"/>
      <use xlink:href="&#x6A;avascript:alert(1)"/>
      <image href="data:image/png;base64,iVBORw0KGgo="/>
      <image href="https://tracker.example/pixel.png"/>
    SVG

    expect(svg).to include(%(<use href="#shape"/>), %(<image href="data:image/png;base64,iVBORw0KGgo="/>))
    expect(svg).not_to match(/javascript|tracker\.example/)
  end

  it "keeps styles that stay inside the file and drops those that load other content" do
    svg = sanitize(<<~SVG)
      <style>.a { fill: url(#gradient); }</style>
      <style>@import url(https://tracker.example/a.css);</style>
      <rect class="a" style="background: url(https://tracker.example/b.png)" width="4" height="4"/>
    SVG

    expect(svg).to include(".a { fill: url(#gradient); }", %(<rect class="a" width="4" height="4"/>))
    expect(svg).not_to include("tracker.example")
  end

  it "returns nothing for content that is not an SVG document" do
    expect(Masterportal::SvgSanitizer.sanitize(%(<svg width="1"><circle r="1"/></svg>))).to be_nil
    expect(Masterportal::SvgSanitizer.sanitize("not an image")).to be_nil
  end
end
