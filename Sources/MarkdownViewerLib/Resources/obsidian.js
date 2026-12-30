// Obsidian-flavoured rendering: YAML frontmatter shown as a masthead, and
// callouts built from blockquotes that start with [!type]. User text only
// reaches the DOM through textContent or by moving already sanitized nodes.
window.MVObsidian = (function() {
    var MAX_VALUE_LENGTH = 2000;
    var MAX_MASTHEAD_LENGTH = 100000;
    var MAX_DEPTH = 5;

    // Canonical callout type -> Font Awesome icon and aliases.
    // https://help.obsidian.md/callouts
    var CALLOUTS = {
        note: { icon: 'fa-pencil', aliases: [] },
        abstract: { icon: 'fa-clipboard-list', aliases: ['summary', 'tldr'] },
        info: { icon: 'fa-circle-info', aliases: [] },
        todo: { icon: 'fa-circle-check', aliases: [] },
        tip: { icon: 'fa-fire', aliases: ['hint', 'important'] },
        success: { icon: 'fa-check', aliases: ['check', 'done'] },
        question: { icon: 'fa-circle-question', aliases: ['help', 'faq'] },
        warning: { icon: 'fa-triangle-exclamation', aliases: ['caution', 'attention'] },
        failure: { icon: 'fa-xmark', aliases: ['fail', 'missing'] },
        danger: { icon: 'fa-bolt', aliases: ['error'] },
        bug: { icon: 'fa-bug', aliases: [] },
        example: { icon: 'fa-list', aliases: [] },
        quote: { icon: 'fa-quote-left', aliases: ['cite'] }
    };

    // Tells frontmatter from Markdown between two horizontal rules, line by
    // line: every unindented line must be a key, a list item, a closing
    // bracket or a comment. A "#" line followed by a blank line is taken for
    // a heading. Keep in step with TOCEntry.isFrontmatter in ContentView.swift.
    function isFrontmatter(lines) {
        var seenKey = false;
        var seenComment = false;
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i];
            if (line.trim() === '') continue;
            if (/^\s*#/.test(line)) {
                if (line.charAt(0) === '#' && i + 1 < lines.length && lines[i + 1].trim() === '') return false;
                seenComment = true;
            } else if (/^[^\s:][^:]*:(\s|$)/.test(line)) {
                seenKey = true;
            } else if (!seenKey || !/^(\s|-(\s|$)|[\]}])/.test(line)) {
                return false;
            }
        }
        return seenKey || !seenComment;
    }

    // Returns {yaml, body} when the text starts with frontmatter, else null.
    function splitFrontmatter(text) {
        var lines = text.replace(/^\uFEFF/, '').split(/\r?\n/);
        var fence = /^---[ \t]*$/;
        if (!fence.test(lines[0])) return null;

        var end = -1;
        for (var i = 1; i < lines.length; i++) {
            if (fence.test(lines[i])) { end = i; break; }
        }
        if (end === -1) return null;

        var inner = lines.slice(1, end);
        if (!isFrontmatter(inner)) return null;

        return { yaml: inner.join('\n'), body: lines.slice(end + 1).join('\n') };
    }

    // Formats a parsed YAML value as one line. The length cap applies while
    // building, because YAML aliases can expand exponentially. What is shown
    // is also deducted from budget.left, shared by the whole masthead.
    function formatValue(value, budget) {
        var limit = Math.max(0, Math.min(MAX_VALUE_LENGTH, budget.left));
        var out = '';
        function add(text) {
            out += text.slice(0, limit + 1 - out.length);
            return out.length <= limit;
        }
        function walk(node, depth) {
            if (node === null || node === undefined) return true;
            if (typeof node !== 'object') return add(String(node));
            if (depth >= MAX_DEPTH) return add('…');
            var isList = Array.isArray(node);
            // Unquoted [[link]] parses as a list holding a one-item list.
            if (isList && node.length === 1 && Array.isArray(node[0]) &&
                node[0].length === 1 && typeof node[0][0] === 'string') {
                return add('[[' + node[0][0] + ']]');
            }
            var keys = Object.keys(node);
            for (var i = 0; i < keys.length; i++) {
                if (i > 0 && !add(', ')) return false;
                if (!isList && !add(keys[i] + ': ')) return false;
                if (!walk(node[keys[i]], depth + 1)) return false;
            }
            return true;
        }
        walk(value, 0);
        budget.left -= out.length;
        return out.length > limit ? out.slice(0, limit) + '…' : out;
    }

    function element(tag, className, text) {
        var el = document.createElement(tag);
        el.className = className;
        if (text !== undefined) el.textContent = text;
        return el;
    }

    function tagList(value, budget) {
        if (!Array.isArray(value)) {
            return formatValue(value, budget).split(/[,\s]+/).filter(function(tag) { return tag !== ''; });
        }
        var tags = [];
        for (var i = 0; i < value.length && budget.left > 0; i++) {
            var tag = formatValue(value[i], budget);
            if (tag !== '') tags.push(tag);
        }
        if (i < value.length) tags.push('…');
        return tags;
    }

    function fillValue(cell, key, value, budget) {
        if (key === 'tags') {
            tagList(value, budget).forEach(function(tag) {
                cell.appendChild(element('span', 'mv-tag', tag));
            });
            return;
        }
        var text = formatValue(value, budget);
        if (typeof value === 'string' && /^https?:\/\/\S+$/i.test(value)) {
            var link = element('a', '', text);
            link.href = value;
            cell.appendChild(link);
        } else {
            cell.textContent = text;
        }
    }

    function renderMasthead(yaml, contentEl) {
        if (yaml.trim() === '') return;

        var data = null;
        try {
            data = jsyaml.load(yaml, { schema: jsyaml.FAILSAFE_SCHEMA });
        } catch (e) {
            console.warn('Frontmatter is not valid YAML:', e.message);
        }
        if (data === null || typeof data !== 'object' || Array.isArray(data)) {
            contentEl.prepend(element('pre', 'mv-frontmatter-raw', yaml));
            return;
        }

        var heading = contentEl.querySelector('h1');
        var title = typeof data.title === 'string' ? data.title.trim() : '';
        var titleShownElsewhere = title !== '' && (!heading || heading.textContent.trim() === title);

        var budget = { left: MAX_MASTHEAD_LENGTH };
        var table = element('table', 'mv-masthead');
        var body = table.appendChild(document.createElement('tbody'));
        Object.keys(data).forEach(function(key) {
            if (key === 'title' && titleShownElsewhere) return;
            var row = body.appendChild(document.createElement('tr'));
            row.setAttribute('data-key', key);
            row.appendChild(element('td', 'mv-key', formatValue(key, budget)));
            fillValue(row.appendChild(element('td', 'mv-value')), key, data[key], budget);
        });

        if (body.children.length > 0) contentEl.prepend(table);
        // Not a heading element: Contents finds headings by position.
        if (title !== '' && !heading) contentEl.prepend(element('div', 'mv-title', title));
    }

    // Unknown types fall back to "note", as in Obsidian.
    function canonicalType(name) {
        return Object.keys(CALLOUTS).filter(function(type) {
            return type === name || CALLOUTS[type].aliases.indexOf(name) !== -1;
        })[0] || 'note';
    }

    // Moves the nodes on the paragraph's first line into titleEl.
    function moveFirstLine(paragraph, titleEl) {
        while (paragraph.firstChild) {
            var node = paragraph.firstChild;
            if (node.nodeName === 'BR') {
                node.remove();
                return;
            }
            var newline = node.nodeType === Node.TEXT_NODE ? node.data.indexOf('\n') : -1;
            if (newline !== -1) {
                titleEl.appendChild(document.createTextNode(node.data.slice(0, newline)));
                node.data = node.data.slice(newline + 1);
                return;
            }
            titleEl.appendChild(node);
        }
    }

    function renderCallout(quote) {
        var paragraph = quote.firstElementChild;
        var first = paragraph && paragraph.nodeName === 'P' ? paragraph.firstChild : null;
        if (!first || first.nodeType !== Node.TEXT_NODE) return;
        var match = /^\[!([^\]\n]+)\]([+-]?)[ \t]*/.exec(first.data);
        if (!match) return;

        // Obsidian allows metadata after a pipe: [!note|wide].
        var name = match[1].split('|')[0].trim().toLowerCase();
        var type = canonicalType(name);
        var foldable = match[2] !== '';
        first.data = first.data.slice(match[0].length);

        var callout = element(foldable ? 'details' : 'div', 'callout');
        callout.setAttribute('data-callout', type);
        if (foldable) callout.open = true;
        if (match[2] === '-') callout.setAttribute('data-start-closed', '');

        var title = callout.appendChild(element(foldable ? 'summary' : 'div', 'callout-title'));
        var icon = title.appendChild(element('i', 'callout-icon fa-solid ' + CALLOUTS[type].icon));
        icon.setAttribute('aria-hidden', 'true');
        var titleText = title.appendChild(element('span', 'callout-title-text'));
        moveFirstLine(paragraph, titleText);
        if (titleText.textContent.trim() === '' && !titleText.querySelector('img')) {
            titleText.textContent = name.charAt(0).toUpperCase() + name.slice(1);
        }
        if (!paragraph.hasChildNodes()) paragraph.remove();

        if (quote.children.length > 0) {
            var content = callout.appendChild(element('div', 'callout-content'));
            while (quote.firstChild) content.appendChild(quote.firstChild);
        }
        quote.replaceWith(callout);
    }

    // Foldable callouts all start open so Mermaid can measure its labels;
    // closeFolded() then closes the ones marked with "-".
    function renderCallouts(contentEl) {
        // Reverse document order handles nested callouts before their parents.
        Array.from(contentEl.querySelectorAll('blockquote')).reverse().forEach(renderCallout);
    }

    function closeFolded(contentEl) {
        contentEl.querySelectorAll('details[data-start-closed]').forEach(function(callout) {
            callout.open = false;
        });
    }

    // Opens every folded block hiding the element. A summary is always
    // visible, so its own block can stay closed.
    function reveal(el) {
        for (var node = el; node && node.parentElement; node = node.parentElement) {
            var parent = node.parentElement;
            if (parent.nodeName === 'DETAILS' && node.nodeName !== 'SUMMARY') parent.open = true;
        }
    }

    // Opens folded callouts containing diagrams, which cannot be measured
    // while hidden. Returns a function that folds them again.
    function openForMeasuring(contentEl) {
        var opened = Array.from(contentEl.querySelectorAll('details.callout:not([open])')).filter(function(callout) {
            return callout.querySelector('svg') !== null;
        });
        opened.forEach(function(callout) { callout.open = true; });
        return function() {
            opened.forEach(function(callout) { callout.open = false; });
        };
    }

    // Google Docs keeps neither classes nor <details>, so rewrite callouts
    // as blockquotes and pills as text. Colours are read from the live page.
    function flattenForDocs(cloneEl, liveEl) {
        var live = liveEl.querySelectorAll('.callout');
        Array.from(cloneEl.querySelectorAll('.callout')).forEach(function(callout, i) {
            var color = window.getComputedStyle(live[i].querySelector('.callout-title')).color;
            var font = document.createElement('font');
            font.setAttribute('color', rgbToHex(color));
            var titleText = callout.querySelector('.callout-title-text');
            while (titleText.firstChild) font.appendChild(titleText.firstChild);

            var quote = document.createElement('blockquote');
            quote.appendChild(document.createElement('p'))
                .appendChild(document.createElement('b'))
                .appendChild(font);
            var content = Array.from(callout.children).filter(function(child) {
                return child.classList.contains('callout-content');
            })[0];
            while (content && content.firstChild) quote.appendChild(content.firstChild);
            callout.replaceWith(quote);
        });

        cloneEl.querySelectorAll('.mv-masthead td').forEach(function(cell) {
            var tags = Array.from(cell.querySelectorAll('.mv-tag'));
            if (tags.length > 0) {
                cell.textContent = tags.map(function(tag) { return tag.textContent; }).join(', ');
            }
            cell.style.cssText = 'border:none;padding:2pt 12pt 2pt 0;vertical-align:top;color:#656d76';
        });
        cloneEl.querySelectorAll('.mv-title').forEach(function(title) {
            title.style.cssText = 'font-size:24pt;font-weight:bold';
        });
    }

    return {
        splitFrontmatter: splitFrontmatter,
        renderMasthead: renderMasthead,
        renderCallouts: renderCallouts,
        closeFolded: closeFolded,
        reveal: reveal,
        openForMeasuring: openForMeasuring,
        flattenForDocs: flattenForDocs
    };
})();
