// Obsidian-flavoured rendering: YAML frontmatter shown as a masthead.
// User text only ever reaches the DOM through textContent.
window.MVObsidian = (function() {
    var MAX_VALUE_LENGTH = 2000;
    var MAX_DEPTH = 5;

    // Returns {yaml, body} when the text starts with frontmatter, else null.
    // The first meaningful line must look like "key:", so a document that
    // merely opens with a horizontal rule is left alone. Keep this rule in
    // step with TOCEntry.bodyLines(of:) in ContentView.swift.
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
        var filled = inner.filter(function(line) { return line.trim() !== ''; });
        var firstEntry = filled.filter(function(line) { return line.charAt(0) !== '#'; })[0];
        if (filled.length > 0 && !/^[^\s:][^:]*:(\s|$)/.test(firstEntry || '')) return null;

        return { yaml: inner.join('\n'), body: lines.slice(end + 1).join('\n') };
    }

    // Formats a parsed YAML value as one line. The length cap applies while
    // building, because YAML aliases can expand exponentially.
    function formatValue(value) {
        var out = '';
        function add(text) {
            out += text.slice(0, MAX_VALUE_LENGTH + 1 - out.length);
            return out.length <= MAX_VALUE_LENGTH;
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
        return out.length > MAX_VALUE_LENGTH ? out.slice(0, MAX_VALUE_LENGTH) + '…' : out;
    }

    function element(tag, className, text) {
        var el = document.createElement(tag);
        el.className = className;
        if (text !== undefined) el.textContent = text;
        return el;
    }

    function tagList(value) {
        var tags = Array.isArray(value) ? value.map(formatValue) : formatValue(value).split(/[,\s]+/);
        return tags.filter(function(tag) { return tag !== ''; });
    }

    function fillValue(cell, key, value) {
        if (key === 'tags') {
            tagList(value).forEach(function(tag) {
                cell.appendChild(element('span', 'mv-tag', tag));
            });
            return;
        }
        var text = formatValue(value);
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

        var table = element('table', 'mv-masthead');
        var body = table.appendChild(document.createElement('tbody'));
        Object.keys(data).forEach(function(key) {
            if (key === 'title' && titleShownElsewhere) return;
            var row = body.appendChild(document.createElement('tr'));
            row.setAttribute('data-key', key);
            row.appendChild(element('td', 'mv-key', key));
            fillValue(row.appendChild(element('td', 'mv-value')), key, data[key]);
        });

        if (body.children.length > 0) contentEl.prepend(table);
        // Not a heading element: Contents finds headings by position.
        if (title !== '' && !heading) contentEl.prepend(element('div', 'mv-title', title));
    }

    return {
        splitFrontmatter: splitFrontmatter,
        renderMasthead: renderMasthead
    };
})();
