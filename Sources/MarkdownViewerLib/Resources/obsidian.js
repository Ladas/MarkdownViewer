// Obsidian-flavoured rendering: YAML frontmatter shown as a masthead, and
// callouts built from blockquotes that start with [!type]. User text only
// reaches the DOM through textContent or by moving already sanitized nodes.
// Highlights, comments, footnotes, custom tasks and block IDs are parser
// extensions; toHTML returns their HTML unsanitized, like marked.parse.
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

    function escapeHTML(text) {
        return text.replace(/[&<>"']/g, function(c) { return '&#' + c.charCodeAt(0) + ';'; });
    }

    // Length of the block comment at the start of the text, or 0. An unclosed
    // comment is left visible rather than hiding the rest of the document.
    // Keep in step with the comment handling in TOCEntry.parse.
    function blockCommentLength(src) {
        var open = /^ {0,3}%%/.exec(src);
        if (!open) return 0;
        var close = src.indexOf('%%', open[0].length);
        if (close === -1) return 0;
        var end = close + 2;
        var rest = /^[ \t]*(?:\n|$)/.exec(src.slice(end));
        if (rest) return end + rest[0].length;
        // Text after a comment on the same line belongs to a paragraph.
        return src.slice(0, close).indexOf('\n') === -1 ? 0 : end;
    }

    // Splits "[^id]: text" and its continuation lines off the start of the text.
    function footnoteDefinition(src) {
        var definition = /^ {0,3}\[\^([^\]\s]+)\]:[ \t]*/;
        var match = definition.exec(src);
        if (!match) return null;

        var length = 0;
        var content = [];
        var indent = null;
        while (length < src.length) {
            var newline = src.indexOf('\n', length);
            var next = newline === -1 ? src.length : newline + 1;
            var line = src.slice(length, newline === -1 ? src.length : newline);
            if (content.length === 0) {
                content.push(line.slice(match[0].length));
            } else if (line.trim() === '') {
                var following = /^\s*\n( {2,}|\t)\S/.exec(src.slice(length - 1, length + 1000));
                if (!following) break;
                content.push('');
            } else {
                var leading = /^(?: {2,4}|\t)/.exec(line);
                if (leading) {
                    if (indent === null) indent = leading[0].length;
                    content.push(line.slice(Math.min(indent, leading[0].length)));
                } else if (content[content.length - 1] === '' || definition.test(line) ||
                           /^ {0,3}(?:#{1,6}\s|>|[-*+]\s|\d+[.)]\s|```|~~~|\||%%|([-*_])(?:[ \t]*\1){2,}[ \t]*$)/.test(line)) {
                    break;
                } else {
                    content.push(line);
                }
            }
            length = next;
        }
        return { raw: src.slice(0, length), id: match[1].toLowerCase(), text: content.join('\n') };
    }

    // Text in which no highlight closes, so that a paragraph full of unclosed
    // markers is searched once and not once per marker.
    var withoutHighlightEnd = '';

    // Position of the "==" closing the highlight at the start of the text, or
    // -1. Skips code spans; the marker must follow text and end at a non-word.
    function highlightEnd(src) {
        if (withoutHighlightEnd.length >= src.length && withoutHighlightEnd.endsWith(src)) return -1;
        var marker = /`+|=+/g;
        marker.lastIndex = 2;
        for (var match = marker.exec(src); match; match = marker.exec(src)) {
            var run = match[0];
            if (run.charAt(0) === '`') {
                var close = marker.lastIndex;
                do {
                    close = src.indexOf(run, close);
                    if (close === -1) break;
                    var end = close + run.length;
                    while (src.charAt(end) === '`') end++;
                    var isSameLength = end - close === run.length;
                    close = end;
                } while (!isSameLength);
                if (close !== -1) marker.lastIndex = close;
            } else if (run.length === 2 && /\S/.test(src.charAt(match.index - 1)) &&
                       !/[\w`]/.test(src.charAt(match.index + 2))) {
                return match.index;
            }
        }
        withoutHighlightEnd = src;
        return -1;
    }

    // Footnotes of the document being parsed: definitions by id, and the
    // notes in order of first reference.
    var footnotes = { definitions: new Map(), ordered: [] };

    function footnoteNumber(note) {
        if (!note.number) {
            footnotes.ordered.push(note);
            note.number = footnotes.ordered.length;
        }
        return note.number;
    }

    // Position of the first marker not preceded by an excluded character, for
    // the parser's "start" hooks. They run for every piece of text, so this
    // avoids scanning the rest of the paragraph with a regular expression.
    function markerStart(src, marker, excludedBefore) {
        var index = src.indexOf(marker);
        while (index > 0 && excludedBefore && excludedBefore.test(src.charAt(index - 1))) {
            index = src.indexOf(marker, index + 1);
        }
        return index === -1 ? undefined : index;
    }

    var EXTENSIONS = [{
        name: 'mvBlockComment',
        level: 'block',
        start: function(src) {
            var paragraph = src.search(/\n[ \t]*\n/);
            var match = /\n {0,3}%%/.exec(paragraph === -1 ? src : src.slice(0, paragraph + 1));
            return match ? match.index + 1 : undefined;
        },
        tokenizer: function(src) {
            var length = blockCommentLength(src);
            if (length > 0) return { type: 'mvBlockComment', raw: src.slice(0, length) };
        },
        renderer: function() { return ''; }
    }, {
        name: 'mvFootnoteDefinition',
        level: 'block',
        tokenizer: function(src) {
            var found = footnoteDefinition(src);
            if (!found) return;
            var token = { type: 'mvFootnoteDefinition', raw: found.raw, tokens: [] };
            if (!footnotes.definitions.has(found.id)) {
                footnotes.definitions.set(found.id, { tokens: token.tokens, isInline: false });
            }
            this.lexer.blockTokens(found.text, token.tokens);
            return token;
        },
        renderer: function() { return ''; }
    }, {
        name: 'mvComment',
        level: 'inline',
        // Not after a digit, so that "100%% or 50%%" is left alone.
        start: function(src) {
            return markerStart(src, '%%', /[\d%]/);
        },
        tokenizer: function(src) {
            if (this.lexer.state.inRawBlock || src.slice(0, 2) !== '%%') return;
            var close = src.indexOf('%%', 2);
            if (close !== -1) return { type: 'mvComment', raw: src.slice(0, close + 2) };
        },
        renderer: function() { return ''; }
    }, {
        name: 'mvHighlight',
        level: 'inline',
        // Not next to a word, so that "x==1 and y==2" is left alone.
        start: function(src) {
            return markerStart(src, '==', /[\w=]/);
        },
        tokenizer: function(src) {
            if (this.lexer.state.inRawBlock) return;
            if (!/^==[^\s=]/.test(src)) return;
            var end = highlightEnd(src);
            if (end === -1) return;
            return {
                type: 'mvHighlight',
                raw: src.slice(0, end + 2),
                tokens: this.lexer.inlineTokens(src.slice(2, end))
            };
        },
        renderer: function(token) { return '<mark>' + this.parser.parseInline(token.tokens) + '</mark>'; }
    }, {
        name: 'mvFootnote',
        level: 'inline',
        start: function(src) {
            var reference = markerStart(src, '[^');
            var inline = markerStart(src, '^[');
            return inline === undefined || reference < inline ? reference : inline;
        },
        tokenizer: function(src) {
            if (this.lexer.state.inRawBlock) return;
            var reference = /^\[\^([^\]\s]+)\]/.exec(src);
            if (reference) {
                var note = footnotes.definitions.get(reference[1].toLowerCase());
                if (note) return { type: 'mvFootnote', raw: reference[0], note: note };
                return;
            }
            var inline = /^\^\[((?:[^\[\]]|\[[^\[\]]*\])+)\]/.exec(src);
            if (inline) {
                return {
                    type: 'mvFootnote',
                    raw: inline[0],
                    note: { tokens: this.lexer.inlineTokens(inline[1]), isInline: true }
                };
            }
        },
        renderer: function(token) {
            var isFirst = !token.note.number;
            var number = footnoteNumber(token.note);
            token.note.isReferenced = true;
            return '<sup class="mv-fnref"><a href="#mv-fn-' + number + '"' +
                (isFirst ? ' id="mv-fnref-' + number + '"' : '') + '>' + number + '</a></sup>';
        }
    }];

    // "- [/] text": keeps the character, as its meaning is up to the author.
    function markCustomTask(item) {
        var block = item.tokens[0];
        var first = block && block.tokens && block.tokens[0];
        if (item.task || !first || first.type !== 'text') return;
        var match = /^\[([^\s\]xX])\]\s+/u.exec(first.text);
        if (!match) return;
        first.text = first.text.slice(match[0].length);
        var html = '<span class="mv-task">' + escapeHTML(match[1]) + '</span> ';
        block.tokens.unshift({ type: 'html', raw: match[0], text: html });
    }

    // Turns a trailing "^block-id" into an anchor. Short or numeric ones are
    // more likely exponents.
    function markBlockID(token) {
        var last = token.tokens && token.tokens[token.tokens.length - 1];
        if (!last || last.type !== 'text') return;
        var match = /(^|\s)\^(?=[\d-]*[A-Za-z])([A-Za-z0-9-]{3,})\s*$/.exec(last.text);
        if (!match || (match[1] === '' && token.tokens.length > 1)) return;
        last.text = last.text.slice(0, match.index).trimEnd();
        var html = '<span id="^' + match[2] + '"></span>';
        if (token.tokens.length === 1 && last.text === '') {
            token.type = 'html';
            token.text = html;
        } else {
            token.tokens.push({ type: 'html', raw: match[0], text: html });
        }
    }

    // Used instead of marked's walkTokens, which copies its list of results
    // for every token.
    function markBlocks(tokens) {
        tokens.forEach(function(token) {
            if (token.type === 'list_item') markCustomTask(token);
            if (token.type === 'paragraph' || token.type === 'text') markBlockID(token);
            if (token.items) markBlocks(token.items);
            if (token.tokens) markBlocks(token.tokens);
        });
    }

    var isExtended = false;

    // Parses Markdown with the Obsidian extensions. The result is not sanitized.
    function toHTML(markdown) {
        if (!isExtended) {
            marked.use({ extensions: EXTENSIONS });
            isExtended = true;
        }

        footnotes = { definitions: new Map(), ordered: [] };
        withoutHighlightEnd = '';
        var tokens = marked.lexer(markdown);
        markBlocks(tokens);
        var html = marked.parser(tokens);

        // Notes can refer to further notes, so the list may grow meanwhile.
        // Notes nobody refers to come last instead of vanishing.
        var items = '';
        function addPending(from) {
            for (var i = from; i < footnotes.ordered.length; i++) {
                var note = footnotes.ordered[i];
                var body = note.isInline
                    ? '<p>' + marked.Parser.parseInline(note.tokens) + '</p>'
                    : marked.Parser.parse(note.tokens);
                items += '<li id="mv-fn-' + (i + 1) + '">' + body +
                    (note.isReferenced ? '<a class="mv-fnback" href="#mv-fnref-' + (i + 1) + '">\u21a9</a>' : '') + '</li>';
            }
            return i;
        }
        var done = addPending(0);
        footnotes.definitions.forEach(function(note) {
            if (note.tokens.length === 0) return;
            footnoteNumber(note);
            done = addPending(done);
        });
        return items ? html + '<section class="mv-footnotes"><ol>' + items + '</ol></section>' : html;
    }

    // Finishes what is simpler on the sanitized page: image sizes given as
    // ![alt|100x50](url), and return links placed on a note's last line.
    function finishInline(contentEl) {
        contentEl.querySelectorAll('img[alt*="|"]').forEach(function(img) {
            var match = /^(.*)\|(\d{1,5})(?:x(\d{1,5}))?$/.exec(img.alt);
            if (!match) return;
            img.alt = match[1];
            img.setAttribute('width', match[2]);
            if (match[3]) img.setAttribute('height', match[3]);
        });
        contentEl.querySelectorAll('.mv-footnotes .mv-fnback').forEach(function(link) {
            var last = link.previousElementSibling;
            if (last && last.nodeName === 'P') last.append(' ', link);
        });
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

        cloneEl.querySelectorAll('mark').forEach(function(mark) {
            var span = document.createElement('span');
            span.style.backgroundColor = '#fff8c5';
            while (mark.firstChild) span.appendChild(mark.firstChild);
            mark.replaceWith(span);
        });
        cloneEl.querySelectorAll('.mv-task').forEach(function(task) {
            task.replaceWith('[' + task.textContent + ']');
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
        toHTML: toHTML,
        finishInline: finishInline,
        splitFrontmatter: splitFrontmatter,
        renderMasthead: renderMasthead,
        renderCallouts: renderCallouts,
        closeFolded: closeFolded,
        reveal: reveal,
        openForMeasuring: openForMeasuring,
        flattenForDocs: flattenForDocs
    };
})();
