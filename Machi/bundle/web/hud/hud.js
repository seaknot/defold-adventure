// The HUD over the game canvas, for web builds. Lua drives it through
// html5.run (Machi/dialog/html_view.lua):
//
//   machiHud.show(view)  draws a view: see Machi/dialog/view.lua
//   machiHud.drain()     returns the player's actions as a JSON array, or ""
//                        when there are none, and clears the queue
//
// Only mouse actions are queued; Defold keeps the keyboard and gamepad.
// This file holds no player-facing text: it all comes from Lua.

(function () {
  "use strict";

  var base = document.currentScript.src.replace(/[^/]*$/, "");
  var queue = [];
  var view = null;
  var root = null;
  var els = null;
  var resized = null;   // redraws when the canvas or a bubble changes size
  var contents = null;  // what the bubbles were last built from, as JSON
  // Up to two, one per speaker: { side, bubbles: [{ el, shape, order,
  // past }] }; `side` is "speech" or "reply" as in the view, and `order` is
  // higher for newer bubbles.
  var columns = [];

  function push(action) {
    queue.push(action);
  }

  function render() {
    if (!els || !view) return;
    // Picks the right glyph shapes and line breaking for the language.
    root.lang = view.language || "en";
    els.prompt.hidden = !view.prompt;
    els.prompt.textContent = view.prompt || "";
    // Built only when the contents change: while the camera moves, only the
    // positions do, and a click needs its element to stay.
    var d = view.dialog;
    var now = JSON.stringify(d ? [root.lang, d.speech && [d.speech.color, d.speech.bubbles],
      d.reply.bubbles, d.choices, d.continue] : null);
    if (now !== contents) {
      contents = now;
      build(d);
    }
    els.bubbles.querySelectorAll("li").forEach(function (li) {
      li.classList.toggle("selected", +li.dataset.index === d.selected);
    });
    drawBubbles();
  }

  // json.encode writes an empty Lua table as {}, not [].
  function list(value) {
    return Array.isArray(value) ? value : [];
  }

  function add(parent, tag, className, text) {
    var el = document.createElement(tag);
    el.className = className;
    if (text !== undefined) el.textContent = text;
    parent.appendChild(el);
    return el;
  }

  // Makes the elements for a dialog, or removes them all without one.
  function build(d) {
    els.bubbles.replaceChildren();
    els.frame.replaceChildren();
    columns = [];
    resized.disconnect();
    resized.observe(root);
    if (!d) return;

    function newBubble(order, past) {
      var shape = document.createElementNS("http://www.w3.org/2000/svg", "path");
      els.frame.appendChild(shape);
      var el = add(els.bubbles, "div", past ? "bubble past" : "bubble");
      resized.observe(el);
      return { el: el, shape: shape, order: order, past: past };
    }
    function said(b, past, color) {
      var bubble = newBubble(b.order, past);
      if (b.name) add(bubble.el, "div", "speaker", b.name);
      add(bubble.el, "div", "text", b.text).style.color = color || "";
      return bubble;
    }

    if (d.speech) {
      var lines = list(d.speech.bubbles);
      var speech = lines.map(function (b, i) {
        return said(b, i < lines.length - 1, d.speech.color);
      });
      if (d.continue) add(speech[speech.length - 1].el, "div", "continue", d.continue);
      columns.push({ side: "speech", bubbles: speech });
    }
    var reply = d.reply.anchor
      ? list(d.reply.bubbles).map(function (b) { return said(b, true); }) : [];
    var choices = list(d.choices);
    if (choices.length > 0) {
      var bubble = newBubble(Infinity, false);
      var ol = add(bubble.el, "ol", "choices");
      choices.forEach(function (text, i) {
        add(ol, "li", "", text).dataset.index = i + 1; // Lua's index
      });
      reply.push(bubble);
    }
    if (reply.length > 0) columns.push({ side: "reply", bubbles: reply });
  }

  function clamp(v, low, high) {
    return Math.max(low, Math.min(high, v));
  }

  // Sets x, y on the bubbles of each column { w, anchor, bubbles: [{ h,
  // order, past }] }: the same rules as Machi/dialog/bubble_layout.lua, which
  // explains them. Returns all the bubbles.
  function place(columns, width, height, gap, margin, space) {
    columns.forEach(function (c) {
      c.x = (c.anchor ? c.anchor.x : width / 2) - c.w / 2;
      c.bottom = c.anchor ? c.anchor.y - gap : height - margin;
    });
    var a = columns[0], b = columns[1];
    if (b && a.anchor && b.anchor) {
      var swap = b.anchor.x < a.anchor.x;
      var left = swap ? b : a, right = swap ? a : b;
      var overlap = left.x + left.w + margin - right.x;
      if (overlap > 0) {
        left.x -= overlap / 2;
        right.x += overlap / 2;
        var shift = Math.max(0, margin - left.x);
        shift += Math.min(0, width - margin - (right.x + right.w + shift));
        left.x += shift;
        right.x += shift;
        a.bottom = b.bottom = Math.min(a.bottom, b.bottom);
      }
    }

    var all = [];
    columns.forEach(function (c) {
      c.x = clamp(c.x, margin, Math.max(margin, width - margin - c.w));
      c.bubbles.forEach(function (bubble) {
        bubble.x = c.x;
        bubble.bottom = c.bottom;
        all.push(bubble);
      });
    });
    all.sort(function (p, q) { return q.order > p.order ? 1 : -1; });
    var limit = height - margin, top = Infinity;
    all.forEach(function (bubble) {
      bubble.y = Math.min(bubble.bottom, limit) - bubble.h;
      limit = bubble.y - space;
      if (!bubble.past) top = Math.min(top, bubble.y);
    });
    if (top < margin) {
      var room = Math.max(0, height - margin - (all[0].y + all[0].h));
      var down = Math.min(margin - top, room);
      all.forEach(function (bubble) { bubble.y += down; });
    }
    return all;
  }

  // A bubble's outline, with a tail down to the speaker's head.
  function outline(b, r, tailW, tailGap) {
    var x0 = b.x, x1 = b.x + b.w, y0 = b.y, y1 = b.y + b.h;
    r = Math.min(r, b.w / 2, b.h / 2);
    var tail = "";
    if (b.anchor && !b.past) {
      // The base sits over the speaker, kept clear of the corners.
      var bx = clamp(b.anchor.x, x0 + r + tailW, Math.max(x0 + r + tailW, x1 - r - tailW));
      var dx = b.anchor.x - bx, dy = b.anchor.y - y1;
      var dist = Math.hypot(dx, dy), len = dist - tailGap;
      if (dy > 0 && len > 0) {
        var tx = bx + dx / dist * len, ty = y1 + dy / dist * len;
        // Curved sides, bowing inward a little, comic style.
        var c = function (sx) {
          return (sx + (tx - sx) * 0.55 + (bx - sx) * 0.35) + " " + (y1 + (ty - y1) * 0.5);
        };
        tail = " L " + (bx + tailW) + " " + y1 +
          " Q " + c(bx + tailW) + " " + tx + " " + ty +
          " Q " + c(bx - tailW) + " " + (bx - tailW) + " " + y1;
      }
    }
    var arc = function (x, y) { return " A " + r + " " + r + " 0 0 1 " + x + " " + y; };
    return "M " + (x0 + r) + " " + y0 + " L " + (x1 - r) + " " + y0 +
      arc(x1, y0 + r) + " L " + x1 + " " + (y1 - r) +
      arc(x1 - r, y1) + tail + " L " + (x0 + r) + " " + y1 +
      arc(x0, y1 - r) + " L " + x0 + " " + (y0 + r) +
      arc(x0 + r, y0) + " Z";
  }

  // Puts the bubbles over the speakers' heads and draws their shapes.
  function drawBubbles() {
    if (!view || !view.dialog || columns.length === 0) return;
    var style = getComputedStyle(els.frame);
    var px = function (name) {
      // Custom properties come back as written ("4.5cqh"); measure them.
      els.probe.style.width = style.getPropertyValue(name);
      return els.probe.getBoundingClientRect().width;
    };
    var outer = root.getBoundingClientRect();
    if (!outer.width || !outer.height) return;
    els.frame.setAttribute("viewBox", "0 0 " + outer.width + " " + outer.height);

    var all = place(columns.map(function (column) {
      var a = view.dialog[column.side].anchor;
      var anchor = a && { x: a.x * outer.width, y: a.y * outer.height };
      var bubbles = column.bubbles.map(function (b) {
        var size = b.el.getBoundingClientRect();
        return {
          el: b.el, shape: b.shape, order: b.order, past: b.past,
          w: size.width, h: size.height, anchor: anchor,
        };
      });
      return { w: bubbles[0].w, anchor: anchor, bubbles: bubbles };
    }), outer.width, outer.height, px("--head-gap"), px("--margin"), px("--past-space"));
    var radius = px("--radius"), tailW = px("--tail-width") / 2, tailGap = px("--tail-gap");
    all.forEach(function (b) {
      b.el.style.left = b.x + "px";
      b.el.style.top = b.y + "px";
      b.shape.setAttribute("d", outline(b, radius, tailW, tailGap));
    });
  }

  // Keeps the overlay on top of the canvas, at its size.
  function track(canvas) {
    function fit() {
      var r = canvas.getBoundingClientRect();
      root.style.left = r.left + "px";
      root.style.top = r.top + "px";
      root.style.width = r.width + "px";
      root.style.height = r.height + "px";
    }
    new ResizeObserver(fit).observe(canvas);
    window.addEventListener("resize", fit);
    window.addEventListener("scroll", fit, true);
    fit();
  }

  function setUp(markup) {
    root = document.createElement("div");
    root.id = "machi-hud";
    root.innerHTML = markup;
    document.body.appendChild(root);
    var q = function (sel) { return root.querySelector(sel); };
    els = {
      prompt: q(".prompt"), frame: q(".frame"), bubbles: q(".bubbles"),
    };
    // Measures CSS lengths for drawBubbles.
    els.probe = document.createElement("div");
    els.probe.style.cssText = "position:absolute;visibility:hidden;height:0";
    root.appendChild(els.probe);
    resized = new ResizeObserver(drawBubbles);

    els.bubbles.addEventListener("mouseover", function (e) {
      var li = e.target.closest("li");
      if (li) push({ type: "hover", index: +li.dataset.index });
    });
    els.bubbles.addEventListener("click", function (e) {
      var li = e.target.closest("li");
      if (li) push({ type: "choose", index: +li.dataset.index });
      else push({ type: "continue" });
    });
    // Don't let the page take focus or select text on click.
    els.bubbles.addEventListener("mousedown", function (e) { e.preventDefault(); });

    track(document.getElementById("canvas"));
    render();
  }

  var css = document.createElement("link");
  css.rel = "stylesheet";
  css.href = base + "hud.css";
  document.head.appendChild(css);

  fetch(base + "hud.html")
    .then(function (r) {
      if (!r.ok) throw new Error(r.status + " " + r.statusText);
      return r.text();
    })
    .then(setUp)
    .catch(function (err) { console.error("machiHud: can't load hud.html:", err); });

  window.machiHud = {
    show: function (v) {
      view = v;
      render();
    },
    drain: function () {
      if (queue.length === 0) return "";
      var out = JSON.stringify(queue);
      queue = [];
      return out;
    },
  };
})();
