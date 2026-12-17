App.Studio.utils.focusContentEditableElement = function(element, options = {}) {
  element.focus({ preventScroll: options.preventScroll || true })

  const range = document.createRange();
  range.selectNodeContents(element);
  range.collapse(false);
  const selection = window.getSelection();
  selection.removeAllRanges();
  selection.addRange(range);
}

App.Studio.utils.htmlToDomElement = function(html) {
  const div = document.createElement('div');
  div.innerHTML = html;

  return div
}

App.Studio.utils.htmlToSingleDomElement = function(html) {
  return App.Studio.utils.htmlToDomElement(html).firstElementChild;
}

const voidElements = [
  "area", "base", "br", "col", "embed", "hr",
  "img", "input", "link", "meta", "param",
  "source", "track", "wbr"
];

App.Studio.utils.validateHTML = function(htmlContent) {
  const parser = new DOMParser();
  const parsedDoc = parser.parseFromString(htmlContent, 'text/html');

  const parserError = parsedDoc.querySelector("parsererror");
  if (parserError) {
    return {
      isValid: false,
      message: "Parsing error detected in HTML.",
      issues: [parserError.textContent]
    };
  }

  const originalTags = htmlContent.match(/<\s*([a-zA-Z0-9-]+)\b[^>]*>/g) || [];
  const allTagNames = originalTags.map(tag => tag.match(/<\s*([a-zA-Z0-9-]+)/)[1]);
  const closedTags = htmlContent.match(/<\/\s*([a-zA-Z0-9-]+)\s*>/g) || [];
  const closedTagNames = closedTags.map(tag => tag.match(/<\/\s*([a-zA-Z0-9-]+)/)[1]);

  const originalTagNames = allTagNames.filter(tag => !voidElements.includes(tag))

  const tagStack = [];
  const issues = [];

  originalTagNames.forEach(tag => tagStack.push(tag));

  closedTagNames.forEach(tag => {
    if (tagStack.includes(tag)) {
      tagStack.splice(tagStack.indexOf(tag), 1);
    } else {
      issues.push(`Unexpected closing tag </${tag}> found.`);
    }
  });

  if (tagStack.length > 0) {
    issues.push(`Unclosed tags: ${tagStack.map(tag => `<${tag}>`).join(', ')}`);
  }

  if (issues.length > 0) {
    return {
      isValid: false,
      message: "HTML structure has issues. See details below.",
      issues: issues
    };
  }

  return {
    isValid: true,
    message: "HTML is valid."
  };
}

App.Studio.utils.removeChildHtmlAttributes = function(element, attributes = []) {
  attributes.forEach((attribute) => {
    element
      .querySelectorAll(`[${attribute}]`)
      .forEach(el => el.removeAttribute(attribute));
  })
}

App.Studio.utils.removeClasses = function(element, classNames) {
  element.classList.remove(...classNames)

  if (element.classList.length === 0) {
    element.removeAttribute("class")
  }
}

App.Studio.utils.hasBlockChildren = (element) => {
  const blockSelectors = [
    "div", "p", "ul", "ol", "li", "section", "article", "header", "footer", "aside", "nav",
    "h1","h2","h3","h4","h5","h6", "blockquote", "pre", "img"
  ];

  return element.querySelector(blockSelectors.join(", ")) !== null;
};

App.Studio.utils.hasNoBlockChildren = (element) => {
  return !App.Studio.utils.hasBlockChildren(element);
};


App.Studio.utils.sanitizeHtml = (input, { allowedTags = [], allowedAttributes = [] }) => {
  const ALLOWED_TAGS = new Set(allowedTags.map(tag => tag.toUpperCase())); // uppercase tagNames
  const ALLOWED_ATTRS = new Set(allowedAttributes); // only class allowed
  const URL_ATTRS = new Set(["href", "src", "action", "formaction", "xlink:href", "data"]);
  const DANGEROUS_URL = /^\s*(javascript|vbscript|data):/i;

  const container = document.createElement('div');
  container.innerHTML = input;

  // remove comments
  const commentWalker = document.createTreeWalker(container, NodeFilter.SHOW_COMMENT, null, false);
  const comments = [];
  let c;
  while ((c = commentWalker.nextNode())) comments.push(c);
  comments.forEach(node => node.remove());

  // sanitize elements
  const elements = Array.from(container.querySelectorAll('*'));
  for (const el of elements) {
    if (!ALLOWED_TAGS.has(el.tagName)) {
      // unwrap disallowed tag (keep children)
      while (el.firstChild) el.parentNode.insertBefore(el.firstChild, el);
      el.remove();
    } else {
      // allowed: strip all attributes except "class"
      const attrs = Array.from(el.attributes);
      for (const a of attrs) {
        const name = a.name.toLowerCase();

        if (!ALLOWED_ATTRS.has(name)) {
          el.removeAttribute(a.name);
          continue;
        }

        if (URL_ATTRS.has(name) && DANGEROUS_URL.test(a.value)) {
          el.removeAttribute(a.name);
        }
      }
    }
  }

  return container.innerHTML;
}

// Mirror of AdminWYSIWYGSanitizer (lib/admin_wysiwyg_sanitizer.rb + lib/wysiwyg_sanitizer.rb).
// If you change these lists, update the Ruby class to match.
App.Studio.utils.ADMIN_WYSIWYG_ALLOWLIST = {
  allowedTags: [
    "div", "p", "ul", "ol", "li", "blockquote", "br", "hr", "a",
    "h1", "h2", "h3", "h4", "h5", "h6",
    "b", "strong", "em", "u", "s", "sub", "sup", "span", "img",
    "table", "caption", "thead", "tr", "th", "tbody", "td", "abbr",
    "i", "figure", "figcaption", "section", "nav",
    "iframe", "object", "param", "embed",
    "input", "label", "form", "button", "textarea", "oembed"
  ],
  allowedAttributes: [
    "href", "style", "target", "class", "id", "name", "alt", "src",
    "align", "border", "cellpadding", "cellspacing", "summary", "scope",
    "title", "allowfullscreen", "frameborder", "height", "width",
    "data-src", "data-path",
    "min-height", "longdesc", "scrolling", "allow", "value", "dir",
    "action", "role", "tabindex", "type", "for",
    "data-toggle", "aria-label", "aria-hidden", "placeholder",
    "aria-expanded", "aria-controls", "aria-labelledby", "aria-describedby",
    "aria-live", "aria-current",
    "rel", "referrerpolicy", "loading",
    "data-gallery", "data-studio-resize", "data-multi-expand",
    "bgcolor", "valign",
    "data-slider", "data-initial-start", "data-end",
    "data-slider-handle", "data-slider-fill",
    "data-dropdown-menu", "data-dropdown", "data-auto-focus",
    "data-magellan", "data-magellan-target",
    "data-sticky-container", "data-sticky", "data-margin-top",
    "data-anchor", "data-sticky-on",
    "data-deep-link", "data-update-history", "data-deep-linking",
    "data-animation-duration", "data-animation-easing",
    "data-threshold", "data-active-class", "data-offset",
    "data-drilldown",
    "data-accordion", "data-accordion-item", "data-tab-content",
    "data-allow-all-closed", "data-accordion-menu",
    "data-reveal", "data-open", "data-close",
    "data-tabs", "aria-selected", "data-tabs-target", "data-tabs-content",
    "data-orbit", "data-slide", "data-slide-active-label",
    "aria-valuenow", "aria-valuemin", "aria-valuemax", "aria-valuetext",
    "data-tooltip", "data-use-m-u-i",
    "data-anim-in-from-left", "data-anim-in-from-right",
    "data-anim-out-to-left", "data-anim-out-to-right",
    "data-options",
    "data-equalizer", "data-equalizer-watch", "data-equalize-on",
    "data-target",
    "data-map", "data-map-center-latitude", "data-map-center-longitude",
    "data-map-zoom", "data-admin-editor", "data-show-admin-shape",
    "data-admin-shape", "data-parent-class", "data-map-layers",
    "data-map-resource", "data-map-phase-id",
    "data-show-more-text", "data-show-less-text",
    "data-pswp-width", "data-pswp-height",
    "data-turbolinks", "data-box-shadow", "data-glightbox",
    "data-list-edit-add-outside", "data-list-edit-add-outside-of",
    "data-list-edit-follower", "data-paired-list",
    "data-template-height",
    "url"
  ]
};

App.Studio.utils.sanitizeAdminHtml = function(html) {
  return App.Studio.utils.sanitizeHtml(html, App.Studio.utils.ADMIN_WYSIWYG_ALLOWLIST);
}

// True when sanitizing would remove something unsafe: embedded scripts or
// styles, event handlers or links with a dangerous protocol. Mirrors
// WYSIWYGSanitizer#stripped? (lib/wysiwyg_sanitizer.rb). Content blocks are
// sanitized here before they are sent, so the server never sees these and
// the studio has to decide about its notice itself.
App.Studio.utils.containsUnsafeHtml = function(html) {
  if (!html) return false;

  const URL_ATTRS = new Set(["href", "src", "action", "formaction", "xlink:href", "data"]);
  const DANGEROUS_URL = /^\s*(javascript|vbscript|data):/i;
  const doc = new DOMParser().parseFromString(html, "text/html");

  if (doc.querySelector("script, style")) return true;

  return Array.from(doc.body.querySelectorAll("*")).some((el) => {
    return Array.from(el.attributes).some((attribute) => {
      const name = attribute.name.toLowerCase();

      return name.startsWith("on") || (URL_ATTRS.has(name) && DANGEROUS_URL.test(attribute.value));
    });
  });
}

// Map embeds are hydrated into live maps for display in the studio, but the
// saved body must always keep the {{projekt_map}} token so the server
// re-renders the map on each request. This strips any hydrated map markup and
// restores the token before a content block is persisted.
App.Studio.utils.resetMapEmbeds = function(html) {
  if (!html || html.indexOf("js-projekt-map-embed") === -1) return html;

  const container = App.Studio.utils.htmlToDomElement(html);

  container.querySelectorAll(".js-projekt-map-embed").forEach((embed) => {
    embed.querySelectorAll(".projekt-map-shortcode").forEach((map) => map.remove());
    embed.querySelectorAll(".js-map-height-control").forEach((control) => control.remove());
    embed.querySelectorAll(".js-map-source-control").forEach((control) => control.remove());

    if (embed.innerHTML.indexOf("{{projekt_map}}") === -1) {
      embed.appendChild(document.createTextNode("{{projekt_map}}"));
    }
  });

  return container.innerHTML;
}

// With the GDPR two-click setting the server renders iframes with an empty
// src (the URL moved to data-src) and the page wraps each one in a consent
// overlay. Both are display state only: this puts the URL back into src and
// drops the overlay markup, so a save can never persist an iframe without
// its URL. The overlay classes are matched as-is because already saved
// bodies carry them too.
App.Studio.utils.restoreConsentIframes = function(html) {
  if (!html || html.indexOf("<iframe") === -1) return html;

  const container = App.Studio.utils.htmlToDomElement(html);

  container.querySelectorAll(".iframe-explainer").forEach((explainer) => explainer.remove());
  container.querySelectorAll(".iframe-wrapper").forEach((wrapper) => wrapper.replaceWith(...wrapper.childNodes));
  container.querySelectorAll("iframe[data-src]").forEach((iframe) => App.Studio.utils.restoreConsentIframeSrc(iframe));

  return container.innerHTML;
}

App.Studio.utils.restoreConsentIframeSrc = function(iframe) {
  if (iframe.getAttribute("src")) return

  iframe.setAttribute("src", iframe.dataset.src);
  iframe.removeAttribute("data-src");
}

// An image with a credit (Dateien, Admin-Bilder) is rendered by the server
// inside a .content-block-image-credit wrapper that also holds the label.
// Both are display state only, the credit lives on the image and not in the
// block. This takes the wrappers out of an element and returns what it
// removed, so the labels can be put back once the block is no longer edited.
App.Studio.utils.unwrapImageCreditsIn = function(element) {
  const removed = [];

  element.querySelectorAll(".content-block-image-credit").forEach((wrapper) => {
    const image = wrapper.querySelector("img");
    const label = wrapper.querySelector(":scope > .image-credit-label");

    if (label) label.remove();

    if (image && label) {
      removed.push({ src: image.getAttribute("src"), wrapper: wrapper.cloneNode(false), label: label });
    }

    wrapper.replaceWith(...wrapper.childNodes);
  });

  return removed;
}

App.Studio.utils.stripImageCredits = function(html) {
  if (!html || html.indexOf("content-block-image-credit") === -1) return html;

  const container = App.Studio.utils.htmlToDomElement(html);

  App.Studio.utils.unwrapImageCreditsIn(container);

  return container.innerHTML;
}

App.Studio.utils.detachedImageCredits = new WeakMap();

// Called before a block is edited: no edit mode ever sees a credit label, so
// none can end up in the code editor or in a saved body.
App.Studio.utils.detachImageCredits = function(contentBlock) {
  const removed = App.Studio.utils.unwrapImageCreditsIn(contentBlock);

  if (removed.length > 0) {
    App.Studio.utils.detachedImageCredits.set(contentBlock, removed);
  }
}

// Called after a block was saved or the edit was cancelled. Waits one tick,
// as a switch between two edit modes leaves the first one before it enters
// the second. An image that was replaced meanwhile stays without a label
// until the page is loaded again.
App.Studio.utils.restoreImageCreditsLater = function(contentBlock) {
  if (!contentBlock || !App.Studio.utils.detachedImageCredits.has(contentBlock)) return;

  setTimeout(() => {
    const contentBlockWrapper = contentBlock.closest(".js-content-block-wrapper");

    if (contentBlockWrapper && contentBlockWrapper.dataset.editMode) return;

    const removed = App.Studio.utils.detachedImageCredits.get(contentBlock);

    if (!removed) return;

    App.Studio.utils.detachedImageCredits.delete(contentBlock);

    removed.forEach(({ src, wrapper, label }) => {
      const image = Array.from(contentBlock.querySelectorAll("img")).find((candidate) => {
        return candidate.getAttribute("src") === src && !candidate.closest(".content-block-image-credit");
      });

      if (!image) return;

      const target = image.parentElement.tagName === "PICTURE" ? image.parentElement : image;

      target.replaceWith(wrapper);
      wrapper.append(target, label);
    });
  }, 0);
}

// The HTML a content block is persisted (or versioned) with: map embeds back
// to their token, consent-processed iframes back to their URL, images
// without their credit label.
App.Studio.utils.persistableContentBlockHtml = function(html) {
  return App.Studio.utils.stripImageCredits(
    App.Studio.utils.restoreConsentIframes(App.Studio.utils.resetMapEmbeds(html))
  );
}

// Elements whose content is not re-indented: whitespace inside them is shown
// as is (pre, textarea) or they hold raw text (style, script).
const formatHTMLVerbatimElements = [
  "pre", "textarea", "listing", "xmp", "plaintext",
  "style", "script", "template", "noscript", "iframe", "noembed", "noframes"
];

// Indents the HTML of a content block for the code editor. A line break is
// only put where the HTML already has whitespace that contains a line break,
// everything else stays as it is: a line break where there was none shows up
// as a space between a link and the punctuation after it or between elements
// placed side by side. So a block saved unchanged from the code editor looks
// exactly as before, and a block keeps the lines it was written with, only
// indented by its nesting.
App.Studio.utils.formatHTML = function(html) {
  const indentString = "  ";
  const tokens = [];

  const template = document.createElement("template");
  template.innerHTML = html;

  const addLineBreak = (depth) => {
    const last = tokens[tokens.length - 1];
    if (last && last.lineBreak) return

    tokens.push({ lineBreak: true, depth: depth });
  };

  const escapeText = (text) => {
    return text
      .replace(/&/g, "&amp;")
      .replace(/ /g, "&nbsp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;");
  };

  const addText = (text, depth) => {
    text.split(/([ \t\r\f]*\n[ \t\n\r\f]*)/).forEach((part, index) => {
      if (index % 2 === 1) {
        addLineBreak(depth);
      } else if (part) {
        tokens.push({ text: escapeText(part) });
      }
    });
  };

  const keepsWhitespace = (element) => {
    if (formatHTMLVerbatimElements.includes(element.localName)) return true

    return /white-space(-collapse)?\s*:\s*(pre|break-spaces)/i.test(element.getAttribute("style") || "");
  };

  const addNodes = (parent, depth) => {
    parent.childNodes.forEach((node) => {
      if (node.nodeType === Node.TEXT_NODE) {
        addText(node.data, depth);
      } else if (node.nodeType === Node.COMMENT_NODE) {
        tokens.push({ text: `<!--${node.data}-->` });
      } else if (node.nodeType === Node.ELEMENT_NODE) {
        addElement(node, depth);
      }
    });
  };

  const addElement = (element, depth) => {
    if (keepsWhitespace(element)) {
      tokens.push({ text: element.outerHTML });
      return
    }

    const tags = element.cloneNode(false).outerHTML;
    const closingTag = `</${element.localName}>`;

    if (!tags.endsWith(closingTag)) {
      tokens.push({ text: tags });
      return
    }

    tokens.push({ text: tags.slice(0, -closingTag.length) });
    addNodes(element, depth + 1);
    tokens.push({ text: closingTag, closingDepth: depth });
  };

  addNodes(template.content, 0);

  const formatted = tokens.map((token, index) => {
    if (!token.lineBreak) return token.text

    const next = tokens[index + 1];
    const depth = next && next.closingDepth !== undefined ? next.closingDepth : token.depth;

    return "\n" + indentString.repeat(depth);
  }).join("");

  return formatted.replace(/^[ \t\n\r\f]+|[ \t\n\r\f]+$/g, "");
}

// Updates the title text of the <rich-tooltip> that wraps a given trigger
// element. Used by stateful toggle buttons whose tooltip text changes with
// their state (e.g. show/hide phase, set/unset default phase, sidebar section).
App.Studio.utils.updateRichTooltipTitle = function(trigger, newTitle) {
  const tooltip = trigger.closest("rich-tooltip");

  if (!tooltip) return

  const titleEl = tooltip.querySelector(".rich-tooltip-content--title");

  if (titleEl) titleEl.textContent = newTitle;
}
