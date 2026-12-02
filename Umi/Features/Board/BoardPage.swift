// The page the board's web view holds, and the two scripts that change it. They are Umi's own: the drawing arrives
// only as an argument of a script and is parsed as SVG, never as part of a script or of the page.
enum BoardPage {
    // Nothing is loaded from anywhere, whatever a drawing asks for; labels are always Noteworthy, whatever a drawing
    // sets.
    static let html = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <style>
        html, body { margin: 0; height: 100%; background: \(BoardPaper.hex); overflow: hidden; }
        svg { display: block; width: 100%; height: 100%; }
        text, tspan { font-family: Noteworthy, "Noteworthy Light", sans-serif !important; }
        .umi-step { opacity: 0; }
        .umi-step.shown { opacity: 1; transition: opacity 0.35s ease-out; }
        </style>
        </head>
        <body>
        <svg id="board" xmlns="http://www.w3.org/2000/svg" viewBox="\(Drawing.viewBox)"></svg>
        </body>
        </html>
        """

    static let clear = """
        document.getElementById('board').replaceChildren();
        return 0;
        """

    // Adds one piece of a drawing; a step may fade in. Returns how many shapes groups were added, or -1 when the
    // markup could not be read as SVG.
    static let append = """
        const parsed = new DOMParser().parseFromString(
          '<svg xmlns="http://www.w3.org/2000/svg">' + markup + '</svg>', 'image/svg+xml');
        if (parsed.getElementsByTagName('parsererror').length > 0) { return -1; }
        const board = document.getElementById('board');
        let count = 0;
        for (const node of Array.from(parsed.documentElement.children)) {
          const imported = document.importNode(node, true);
          if (!isStep) { board.appendChild(imported); count += 1; continue; }
          const wrapper = document.createElementNS('http://www.w3.org/2000/svg', 'g');
          wrapper.setAttribute('class', fades ? 'umi-step' : 'umi-step shown');
          wrapper.appendChild(imported);
          board.appendChild(wrapper);
          if (fades) {
            requestAnimationFrame(() => requestAnimationFrame(() => wrapper.classList.add('shown')));
          }
          count += 1;
        }
        return count;
        """
}
