# Prints the document of a PdfServices::ProjektArchive with Chrome. Every page carries the name
# of the project, its address, the time of the download and its number.
class PdfServices::ProjektArchivePdf
  MARGIN = { top: "21mm", right: "15mm", bottom: "18mm", left: "15mm" }.freeze
  BAND = "width:100%;margin:0 15mm;font-family:Arial,Helvetica,sans-serif;font-size:8px;line-height:1.35;" \
         "color:#3b4148;display:flex;justify-content:space-between;gap:8mm;".freeze

  def initialize(archive, html)
    @archive = archive
    @html = html
  end

  # The document holds all its images and fonts: no script runs and nothing is loaded.
  def call
    Grover.new(
      @html,
      display_header_footer: true,
      header_template: header,
      footer_template: footer,
      margin: MARGIN,
      outline: true,
      tagged: true,
      wait_until: "load",
      java_script_enabled: false
    ).to_pdf
  end

  def header
    <<~HTML
      <div style="#{BAND}border-bottom:0.5px solid #9aa1a9;padding-bottom:1.5mm;align-items:flex-end;">
        <span style="font-weight:bold;">#{escape(@archive.title)}</span>
        <span style="flex:none;">#{text(:created, time: @archive.time(@archive.created_at))}</span>
      </div>
    HTML
  end

  def footer
    page = text(:page, number: "{number}", total: "{total}")
      .sub("{number}", '<span class="pageNumber"></span>')
      .sub("{total}", '<span class="totalPages"></span>')

    <<~HTML
      <div style="#{BAND}border-top:0.5px solid #9aa1a9;padding-top:1.5mm;align-items:flex-start;">
        <span style="overflow-wrap:anywhere;">#{escape(@archive.page_url)}</span>
        <span style="flex:none;">#{page}</span>
      </div>
    HTML
  end

  private

    def text(key, **values)
      escape(I18n.t("adm.projekts.projekts.archive.#{key}", **values))
    end

    def escape(value)
      ERB::Util.html_escape(value)
    end
end
