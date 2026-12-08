module CopiedContentBlockHelpers
  # A block as the studio copy button puts it on the clipboard: styled by the
  # author without trailing semicolons, with the attributes Foundation and the
  # link-out handling add at runtime (role, aria-expanded, rel).
  def copied_content_block_html
    <<~HTML.squish
      <ul class="accordion" data-accordion="" data-allow-all-closed="true" role="tablist">
        <li class="accordion-item" data-accordion-item="" role="presentation">
          <a class="accordion-title" href="#" role="tab" aria-selected="false" aria-expanded="false"
             style="color: var(--brand-color, #0b5b58); position: relative; text-transform: uppercase">Spielregeln</a>
          <div class="accordion-content" data-tab-content="" role="tabpanel" aria-hidden="true"
               style="position: relative; z-index: 1; transform: translateY(-50%);
                      background: linear-gradient(135deg, var(--brand-color) 0%, #fff 100%)">
            <a class="button" href="https://www.rastatt.de" target="_blank" rel="noopener noreferrer"
               style="min-height: 44px; display: inline-flex">Mehr erfahren</a>
          </div>
        </li>
      </ul>
    HTML
  end

  def copied_content_block_styles
    [
      "color:var(--brand-color, #0b5b58)",
      "position:relative",
      "text-transform:uppercase",
      "z-index:1",
      "transform:translateY(-50%)",
      "background:linear-gradient(135deg, var(--brand-color) 0%, #fff 100%)",
      "min-height:44px"
    ]
  end
end

RSpec.configure do |config|
  config.include CopiedContentBlockHelpers
end
