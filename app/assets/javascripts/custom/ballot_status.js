(function() {
  "use strict";

  // The status of a ballot above the list of a budget (Budgets::Ballot::StatusComponent, form
  // decided 05.12.2026). The server draws the state; this script makes giving a vote a moment:
  // the vote flies from its button into the track and becomes a piece there, the figure counts,
  // a short note names the choice, and once nothing more can be chosen the pieces hop once.
  // Before the click it shows what a vote would leave. All of this is decoration: the state
  // stays text and a progress bar with a value, and whoever has asked their device for less
  // motion gets none of the movement.
  App.BallotStatus = {
    NOTE_TIME: 2600,

    initialize: function() {
      if (this.bound) {
        return;
      }

      this.bound = true;
      this.turn = 0;

      const stuck = () => {
        this.stuckFrame = this.stuckFrame || window.requestAnimationFrame(() => this.markStuck());
      };

      window.addEventListener("scroll", stuck, { passive: true });
      window.addEventListener("resize", stuck);
      $(document).on("turbolinks:load ajax:complete", stuck);
      stuck();

      $(document).on("ajax:beforeSend", ".supports.-counter form", (event) => {
        if (!event.isDefaultPrevented()) {
          this.sent(event.currentTarget);
        }
      });

      $(document).on("ajax:error", ".supports.-counter form", () => this.dropFlight());

      $(document).on("click", ".js-ballot-finish", (event) => this.finish(event.currentTarget));

      // After a click the list is drawn anew under a resting pointer: no preview until the
      // pointer really moves.
      document.addEventListener("click", (event) => {
        if (this.buttonOf(event.target)) {
          this.rest = event.detail ? { x: event.clientX, y: event.clientY } : null;
        }
      }, true);

      document.addEventListener("pointerover", (event) => {
        const button = this.buttonOf(event.target);

        if (button && event.pointerType === "mouse" && !this.rest) {
          this.show(button);
        }
      });

      document.addEventListener("pointermove", (event) => {
        if (!this.rest || Math.abs(event.clientX - this.rest.x) + Math.abs(event.clientY - this.rest.y) < 5) {
          return;
        }

        this.rest = null;
        const button = this.buttonOf(event.target);

        if (button && event.pointerType === "mouse") {
          this.show(button);
        }
      });

      document.addEventListener("pointerout", (event) => {
        const button = this.buttonOf(event.target);

        if (button && !button.contains(event.relatedTarget)) {
          this.hide();
        }
      });

      document.addEventListener("focusin", (event) => {
        const button = this.buttonOf(event.target);

        if (button && button.matches(":focus-visible")) {
          this.show(button);
        } else {
          this.hide();
        }
      });
    },

    // The confirmation takes the place of the sheet it was opened from, so that closing it leads
    // straight back to the list.
    finish: function(button) {
      if (button.closest("dialog")) {
        App.SharedModal.close(button);
      }

      App.SharedModal.open("ballot_finished");
    },

    root: function() {
      return document.getElementById("ballot_status");
    },

    // Marks the status once it has reached the place where it stays in view: from there on it
    // is the upper edge of its card, no longer the line below the head of the phase.
    markStuck: function() {
      const root = this.root();

      this.stuckFrame = null;

      if (!root) {
        return;
      }

      const style = window.getComputedStyle(root);
      const place = style.position === "sticky" ? parseFloat(style.top) : NaN;

      root.classList.toggle("-stuck", !isNaN(place) && root.getBoundingClientRect().top <= place + 0.5);
    },

    figures: function() {
      return document.getElementById("ballot_status_figures");
    },

    calm: function() {
      return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    },

    // On a small screen the status is fixed at the bottom edge.
    fixed: function() {
      const root = this.root();

      return !!root && window.getComputedStyle(root).position === "fixed";
    },

    // The button of a card that gives a vote in a budget or takes it back.
    buttonOf: function(target) {
      const button = target && target.closest ? target.closest(".js-support-button") : null;

      return button && this.markOf(button) && this.root() ? button : null;
    },

    // What a vote is worth stands beside its button (Budgets::Investments::BallotComponent).
    markOf: function(button) {
      const area = button.closest(".supports");

      return area ? area.querySelector(".js-ballot-worth") : null;
    },

    worthOf: function(button) {
      const mark = this.markOf(button);
      const choice = button.closest(".supports").querySelector("select[name='line_weight']");

      return choice && !button.classList.contains("-voted") ? Number(choice.value) : Number(mark.dataset.worth);
    },

    format: function(number) {
      const delimiter = this.root().dataset.delimiter || "";

      return String(Math.round(number)).replace(/\B(?=(\d{3})+(?!\d))/g, delimiter);
    },

    stateOf: function(figures) {
      return {
        left: Number(figures.dataset.left),
        spent: Number(figures.dataset.spent),
        limit: Number(figures.dataset.limit),
        done: figures.dataset.done === "true"
      };
    },

    // ---------- the flight of a vote ----------

    sent: function(form) {
      const button = form.querySelector(".js-support-button");
      const root = this.root();

      if (!root || !button || !this.markOf(button)) {
        return;
      }

      this.hide();
      this.dropFlight();

      if (button.classList.contains("-voted") || this.calm()) {
        return;
      }

      const track = root.querySelector(".ballot-status--track").getBoundingClientRect();
      const from = button.getBoundingClientRect();
      const state = this.stateOf(this.figures());

      if (!track.width || track.bottom < 0 || track.top > window.innerHeight || !state.limit) {
        return;
      }

      this.fly(
        { x: from.left + from.width / 2, y: from.top + from.height / 2 },
        { x: track.left + Math.min(track.width - 8, track.width * state.spent / state.limit + 10),
          y: track.top + track.height / 2 }
      );
    },

    // Across evenly, up or down on its own curve, which bends the path.
    fly: function(from, to) {
      const flight = { done: false, pending: null };
      const dot = document.createElement("div");
      const dx = to.x - from.x;
      const dy = to.y - from.y;
      const time = Math.max(380, Math.min(620, 300 + Math.hypot(dx, dy) * 0.35));

      dot.className = "ballot-flight";
      dot.setAttribute("aria-hidden", "true");
      dot.innerHTML = "<i></i>";
      dot.style.left = from.x + "px";
      dot.style.top = from.y + "px";
      document.body.appendChild(dot);
      flight.dot = dot;
      this.flight = flight;

      dot.animate([{ transform: "translateX(0)" }, { transform: "translateX(" + dx + "px)" }],
                  { duration: time, easing: "cubic-bezier(.45, 0, .55, 1)", fill: "forwards" });

      dot.firstChild.animate([
        { transform: "translateY(0) scale(.5)", opacity: 0 },
        { transform: "translateY(" + (dy * 0.12) + "px) scale(1.15)", opacity: 1, offset: 0.18 },
        { transform: "translateY(" + dy + "px) scale(.75)", opacity: 1 }
      ], { duration: time, easing: dy < 0 ? "cubic-bezier(.3, .6, .4, 1)" : "cubic-bezier(.6, 0, .8, .5)",
           fill: "forwards" }).onfinish = () => {
        dot.remove();
        flight.done = true;

        if (flight.pending && this.flight === flight) {
          this.flight = null;
          this.apply(flight.pending);
        }
      };
    },

    // The request failed or another one started: the vote on its way is taken off the page.
    dropFlight: function() {
      const flight = this.flight;

      this.flight = null;

      if (!flight) {
        return;
      }

      if (flight.dot) {
        flight.dot.remove();
      }

      if (flight.pending) {
        this.apply(flight.pending);
      }
    },

    // ---------- the answer of the server ----------

    // Called by budgets/ballot/lines/_refresh_status.js.erb with the status as it is now:
    // figures (the redrawn #ballot_status_figures), count (the redrawn number of choices),
    // note and noteShort (what was done, for a large and a small screen), live (the same for
    // a screen reader) and given (whether a vote was given or taken back).
    refresh: function(data) {
      if (this.flight && !this.flight.done) {
        this.flight.pending = data;
      } else {
        this.flight = null;
        this.apply(data);
      }
    },

    apply: function(data) {
      const old = this.figures();
      const fresh = data.figures;

      if (!old || !fresh) {
        return;
      }

      this.clearPreview();

      const before = this.stateOf(old);
      const after = this.stateOf(fresh);
      const changed = before.spent !== after.spent;
      const given = after.spent > before.spent;
      const moves = changed && !this.calm();
      const cheer = changed && after.done && !before.done;
      const turn = ++this.turn;

      window.clearTimeout(this.noteTimer);
      window.clearTimeout(this.cheerTimer);
      window.cancelAnimationFrame(this.counting);
      this.noteHtml = null;

      this.count(data.count, moves);
      this.announce(changed ? data.live + " " + fresh.dataset.live : fresh.dataset.live);

      if (!changed) {
        old.replaceWith(fresh);
        return;
      }

      this.markNew(old, fresh, before, moves && given);

      const oldTrack = old.querySelector(".ballot-status--track");
      const freshTrack = fresh.querySelector(".ballot-status--track");
      const oldFree = old.querySelector(".ballot-status--free");
      const clears = moves && !given && !oldTrack.querySelector(".-slot");

      if (clears) {
        freshTrack.replaceWith(oldTrack);
      }

      old.replaceWith(fresh);

      if (clears) {
        this.clear(oldTrack, freshTrack, after, turn);
      }

      this.figure(fresh, oldFree, before, after, moves);

      if (!cheer) {
        this.note(this.noteFor(data, given));
      } else if (moves) {
        this.cheerTimer = window.setTimeout(() => {
          if (this.turn === turn) {
            this.cheer();
          }
        }, this.root().dataset.style === "money" ? 700 : 260);
      }
    },

    // A new piece grows out of the free rest, in the colour of the button, then takes the
    // colour of the client. Without motion it only shows that colour for a moment.
    markNew: function(old, fresh, before, grows) {
      const known = Array.from(old.querySelectorAll(".ballot-status--piece[data-id]")).map((piece) => piece.dataset.id);
      const pieces = Array.from(fresh.querySelectorAll(".ballot-status--piece[data-id]"))
                          .filter((piece) => !known.includes(piece.dataset.id));

      pieces.forEach((piece, index) => {
        piece.classList.add("-new");
        piece.style.setProperty("--ballot-delay", (index * 70) + "ms");
      });

      const track = fresh.querySelector(".ballot-status--track");

      if (!grows || !pieces.length || track.querySelector(".-slot")) {
        return;
      }

      let empty = track.querySelector(".-empty");

      if (!empty) {
        empty = document.createElement("span");
        empty.className = "ballot-status--piece -empty -null";
        empty.setAttribute("aria-hidden", "true");
        empty.style.flexGrow = 0;
        track.appendChild(empty);
        window.setTimeout(() => empty.remove(), 460);
      }

      empty.classList.add("-yields");
      empty.style.setProperty("--ballot-from", before.left);
    },

    // A piece that is taken back gives its room to the free rest, then the new track comes in.
    clear: function(oldTrack, freshTrack, after, turn) {
      const kept = Array.from(freshTrack.querySelectorAll(".ballot-status--piece[data-id]")).map((piece) => piece.dataset.id);
      let empty = oldTrack.querySelector(".-empty");

      if (!empty) {
        empty = document.createElement("span");
        empty.className = "ballot-status--piece -empty -null";
        empty.setAttribute("aria-hidden", "true");
        empty.style.flexGrow = 0;
        oldTrack.appendChild(empty);
      }

      // The track was taken off the page and put back: what grew into it earlier must not grow again.
      oldTrack.querySelectorAll(".-new, .-yields").forEach((piece) => piece.classList.remove("-new", "-yields"));
      oldTrack.getBoundingClientRect();
      oldTrack.classList.add("-clearing");

      oldTrack.querySelectorAll(".ballot-status--piece[data-id]").forEach((piece) => {
        if (!kept.includes(piece.dataset.id)) {
          piece.style.flexGrow = 0;
          piece.classList.add("-gone");
        }
      });

      empty.classList.remove("-null");
      empty.style.flexGrow = after.left;

      window.setTimeout(() => {
        if (oldTrack.isConnected) {
          oldTrack.replaceWith(freshTrack);
        }
      }, 280);
    },

    // The figure of what is left counts from the old value to the new one. Once nothing is
    // left, the check that takes its place is drawn.
    figure: function(fresh, oldFree, before, after, moves) {
      const free = fresh.querySelector(".ballot-status--free");
      const amount = free.querySelector(".ballot-status--amount");
      const done = free.querySelector(".ballot-status--done");
      const money = this.root().dataset.style === "money";

      if (!moves) {
        return;
      }

      if (!money) {
        if (amount) {
          amount.animate([{ transform: "translateY(-7px)", opacity: 0 }, { transform: "none", opacity: 1 }],
                         { duration: 220, easing: "ease-out" });
        } else if (done) {
          done.classList.add("-draws");
        }

        return;
      }

      if (amount) {
        this.run(amount, before.left, after.left);
      } else if (done && oldFree && oldFree.querySelector(".ballot-status--amount")) {
        free.replaceWith(oldFree);
        this.run(oldFree.querySelector(".ballot-status--amount"), before.left, 0, () => {
          done.classList.add("-draws");
          oldFree.replaceWith(free);
        });
      } else if (done) {
        done.classList.add("-draws");
      }
    },

    run: function(amount, from, to, then) {
      const start = window.performance.now();
      const time = 620;
      const step = from % 100 === 0 && to % 100 === 0 ? 100 : 1;

      const tick = (now) => {
        const part = Math.min(1, (now - start) / time);
        const eased = 1 - Math.pow(1 - part, 3);

        amount.textContent = this.format(part < 1 ? Math.round((from + (to - from) * eased) / step) * step : to);

        if (part < 1) {
          this.counting = window.requestAnimationFrame(tick);
        } else if (then) {
          then();
        }
      };

      this.counting = window.requestAnimationFrame(tick);
    },

    // The number of choices on the button that opens the own votes.
    count: function(fresh, moves) {
      const old = document.getElementById("ballot_status_count");

      if (!old || !fresh) {
        return;
      }

      const changed = old.textContent.trim() !== fresh.textContent.trim();

      old.replaceWith(fresh);

      if (changed && moves && fresh.firstElementChild) {
        fresh.firstElementChild.animate(
          [{ transform: "scale(1)" }, { transform: "scale(1.3)", background: "#ffa630" }, { transform: "scale(1)" }],
          { duration: 360, easing: "ease-out" }
        );
      }
    },

    announce: function(text) {
      const region = document.getElementById("ballot_status_live");

      if (region) {
        region.textContent = text;
      }
    },

    noteFor: function(data, given) {
      const check = given ? "<i class=\"fas fa-check\" aria-hidden=\"true\"></i>" : "";
      const long = document.createElement("span");
      const short = document.createElement("span");

      long.className = "-long";
      long.textContent = data.note;
      short.className = "-short";
      short.textContent = data.noteShort;

      return check + long.outerHTML + short.outerHTML;
    },

    // For a moment the note stands where the state is written.
    note: function(html) {
      this.noteHtml = html;
      this.write();

      this.noteTimer = window.setTimeout(() => {
        this.noteHtml = null;
        this.write();
      }, this.NOTE_TIME);
    },

    // What a vote would leave goes before what was just done.
    write: function() {
      const figures = this.figures();
      const state = figures ? figures.querySelector(".ballot-status--state") : null;

      if (!state) {
        return;
      }

      const html = this.previewHtml || this.noteHtml;

      if (html) {
        state.querySelector(".ballot-status--note").innerHTML = html;
      }

      state.classList.toggle("-noted", !!html);
    },

    // Once nothing more can be chosen, the pieces hop one after the other.
    cheer: function() {
      const figures = this.figures();
      const pieces = figures ? figures.querySelectorAll(".ballot-status--piece:not(.-empty)") : [];
      const step = Math.min(55, 420 / Math.max(pieces.length, 1));

      pieces.forEach((piece, index) => {
        piece.animate(
          [{ transform: "translateY(0)" }, { transform: "translateY(-6px)", offset: 0.4 }, { transform: "translateY(0)" }],
          { duration: 380, delay: index * step, easing: "cubic-bezier(.3, 0, .3, 1)" }
        );
      });
    },

    // ---------- what a vote would leave, before it is given ----------

    show: function(button) {
      window.clearTimeout(this.showTimer);

      if (this.fixed() || (this.flight && !this.flight.done)) {
        return;
      }

      this.showTimer = window.setTimeout(() => this.preview(button), 90);
    },

    hide: function() {
      window.clearTimeout(this.showTimer);
      this.clearPreview();
    },

    preview: function(button) {
      const figures = this.figures();

      if (!figures || !button.isConnected) {
        return;
      }

      this.clearPreview();

      const root = this.root();
      const state = this.stateOf(figures);
      const voted = button.classList.contains("-voted");
      const worth = this.worthOf(button);
      const left = voted ? state.left + worth : state.left - worth;
      const track = figures.querySelector(".ballot-status--track");
      const id = this.markOf(button).dataset.id;

      if (!worth || left < 0) {
        return;
      }

      if (voted) {
        track.querySelectorAll(".ballot-status--piece[data-id='" + id + "']").forEach((piece) => piece.classList.add("-leaving"));
      } else if (track.querySelector(".-slot")) {
        Array.from(track.querySelectorAll(".-slot.-empty")).slice(0, worth).forEach((piece) => piece.classList.add("-ghost"));
      } else {
        const empty = track.querySelector(".-empty");
        const ghost = document.createElement("span");

        if (!empty) {
          return;
        }

        ghost.className = "ballot-status--piece -ghost";
        ghost.setAttribute("aria-hidden", "true");
        ghost.style.flexGrow = worth;
        empty.dataset.grow = empty.style.flexGrow;
        empty.style.flexGrow = state.left - worth;
        empty.classList.toggle("-null", state.left === worth);
        track.insertBefore(ghost, empty);
      }

      let text;

      if (left === 0) {
        text = root.dataset.previewComplete;
      } else if (root.dataset.style === "money") {
        text = root.dataset.preview.replace("%{n}", this.format(left));
      } else {
        text = left === 1 ? root.dataset.previewOne : root.dataset.previewOther.replace("%{n}", left);
      }

      const words = document.createElement("span");

      words.textContent = text;
      this.previewHtml = words.outerHTML;
      this.write();
    },

    clearPreview: function() {
      const figures = this.figures();

      if (!this.previewHtml || !figures) {
        this.previewHtml = null;
        return;
      }

      this.previewHtml = null;

      figures.querySelectorAll(".ballot-status--piece.-ghost:not(.-slot)").forEach((piece) => piece.remove());
      figures.querySelectorAll(".ballot-status--piece.-ghost").forEach((piece) => piece.classList.remove("-ghost"));
      figures.querySelectorAll(".ballot-status--piece.-leaving").forEach((piece) => piece.classList.remove("-leaving"));

      figures.querySelectorAll(".ballot-status--piece[data-grow]").forEach((piece) => {
        piece.style.flexGrow = piece.dataset.grow;
        piece.classList.remove("-null");
        delete piece.dataset.grow;
      });

      this.write();
    }
  };
}).call(this);
