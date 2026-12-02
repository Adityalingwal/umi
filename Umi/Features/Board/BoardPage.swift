// The page the board's web view holds, and the script that changes it. They are Umi's own: the drawing arrives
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

    // Shows pieces of a drawing, after clearing the page first when the drawing is a different one, in one go so no
    // empty page shows between. A step may fade in. Returns how many groups were added, or -1 when a piece could
    // not be read as SVG.
    static let show = """
        const board = document.getElementById('board');
        if (clears) { board.replaceChildren(); }
        let count = 0;
        for (const piece of pieces) {
          const parsed = new DOMParser().parseFromString(
            '<svg xmlns="http://www.w3.org/2000/svg">' + piece.markup + '</svg>', 'image/svg+xml');
          if (parsed.getElementsByTagName('parsererror').length > 0) { return -1; }
          for (const node of Array.from(parsed.documentElement.children)) {
            const imported = document.importNode(node, true);
            count += 1;
            if (!piece.isStep) { board.appendChild(imported); continue; }
            const wrapper = document.createElementNS('http://www.w3.org/2000/svg', 'g');
            wrapper.setAttribute('class', piece.fades ? 'umi-step' : 'umi-step shown');
            wrapper.appendChild(imported);
            board.appendChild(wrapper);
            if (piece.fades) {
              requestAnimationFrame(() => requestAnimationFrame(() => wrapper.classList.add('shown')));
            }
          }
        }
        return count;
        """
}
