# The HTML block of the demo's Mitmachboxen page: what the box is, how it works, and the
# demo projekts that use it. Inline styles only, so the block stays editable in the studio.
module DemoInstance::MitmachboxenPage
  STEPS = [
    ["Fragen stellen", "Die Verwaltung legt im Projekt eine Mitmachbox-Phase an und formuliert ihre Fragen."],
    ["Vor Ort antworten", "Die Box steht auf dem Markt, im Rathaus oder beim Stadtfest. Wer vorbeikommt, " \
                          "antwortet per Knopfdruck, ganz ohne Anmeldung."],
    ["Ergebnisse sehen", "Die Antworten von der Box und aus der Online-Beteiligung laufen im Projekt " \
                         "zusammen und lassen sich gemeinsam auswerten."]
  ].freeze

  def self.html(projekts)
    <<~HTML
      <div style="max-width: 960px; margin: 0 auto; padding: 32px 16px; line-height: 1.6;">
        <p style="font-size: 1.25rem; margin: 0 0 24px;">
          Nicht alle Menschen beteiligen sich online. Die Mitmachbox bringt die Beteiligung dorthin,
          wo die Menschen sind, und verbindet die Antworten vor Ort mit dem Projekt auf der Plattform.
        </p>
        <h2 style="font-size: 1.5rem; margin: 32px 0 16px;">So funktioniert es</h2>
        <ol style="list-style: none; padding: 0; margin: 0; display: flex; flex-wrap: wrap; gap: 16px;">
          #{steps_html}
        </ol>
        <h2 style="font-size: 1.5rem; margin: 40px 0 16px;">Die Mitmachbox in unseren Demo-Projekten</h2>
        <ul style="padding-left: 20px; margin: 0;">
          #{projekts_html(projekts)}
        </ul>
        <p style="margin: 32px 0 0;">
          Mehr zur Mitmachbox finden Sie auf <a href="https://mitmachboxen.de">mitmachboxen.de</a>.
        </p>
      </div>
    HTML
  end

  def self.steps_html
    STEPS.each_with_index.map do |(title, text), index|
      <<~STEP.strip
        <li style="flex: 1 1 240px; border: 1px solid #d0d5dd; border-radius: 8px; padding: 20px;">
          <p style="font-weight: 700; font-size: 1.125rem; margin: 0 0 8px;">#{index + 1}. #{title}</p>
          <p style="margin: 0;">#{text}</p>
        </li>
      STEP
    end.join("\n")
  end

  def self.projekts_html(projekts)
    projekts.map do |projekt|
      link = %(<a href="#{ERB::Util.html_escape(projekt.url)}">#{ERB::Util.html_escape(projekt.name)}</a>)
      %(<li style="margin-bottom: 8px;">#{link}</li>)
    end.join("\n")
  end
end
