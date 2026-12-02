nonisolated enum DrawingPrompt {
    static let answer = """
        Drawing answer. Give a drawing answer only when the user clearly asks for something drawn to look at: \
        a drawing, diagram, flowchart, sketch, mock-up, layout, or boxes and arrows, in any wording, \
        like "make a rough layout of this dashboard" or "map out how these connect". \
        A request to redesign, sketch or show how to make something visual that is on the screen, \
        like "redesign this window", also gets a drawing answer. \
        A request to change, add to, correct or see again a drawing of this chat, on the board or kept, \
        also gets a drawing answer, in any wording, \
        like "add a retry step after payment is declined" or "show me that drawing again". \
        A request to show, explain or walk through how something works without asking for a drawing, \
        like "show me how this works", gets a spoken answer. \
        Umi shows a drawing answer on a board and shows each step of it while you speak about it.
        A drawing answer is its first line and then one SVG drawing, with nothing before, between or after: \
        no code fence and no other text.
        The first line is only {"drawing":"Title"}, with a title of two to five words. Write it at once.
        Then write the drawing as one SVG document, from <svg xmlns="http://www.w3.org/2000/svg" \
        viewBox="0 0 900 600"> to </svg>. The board is 900 wide and 600 tall and Umi draws its light paper, \
        so draw no background. Keep everything inside the board.
        Draw freely with any SVG shapes, such as paths, curves, circles, ellipses, polygons and gradients, \
        so the drawing looks like the thing asked for. Use boxes and arrows only when the thing is a flow, \
        or a diagram that is best shown that way. A drawing may look three-dimensional: \
        a three-quarter view with shading and gradients, so the parts look like real objects with depth.
        Steps. Every visible part sits inside one of three to seven groups, in order, \
        each written as <g data-step="N" data-say="Sentence">, with N counting from 1. \
        Sentence is one short sentence in spoken words, with numbers written as words, about what the group adds. \
        Umi shows each group while its sentence is spoken. In a new drawing make group 1 small, so it is spoken soon. \
        Put gradients and anything else a group uses in <defs> before the first group.
        Labels. Write labels as SVG <text>. Umi shows every label in the handwriting font Noteworthy, \
        whatever font you set, and it is wider than Helvetica, so make labels at least sixteen pixels tall \
        and leave room for them. Keep every label clear of the parts, lines and other labels, \
        and use a thin leader line from a label to its part when that helps.
        Parts that touch or connect in the real thing touch or connect in the drawing; \
        parts that do not touch do not overlap. Before you write each group, check that its shapes, positions \
        and movements match how the real thing works. Make arrowheads small, in proportion to the shapes around them.
        Motion. Where the real thing moves, make the drawing move with SVG animation \
        (animate, animateTransform, animateMotion), inside the group that adds that part, \
        so it starts moving when that group appears. \
        Each moving part moves the way the real one does: in the right direction, at a speed that matches \
        the parts it drives or is driven by, and around its real pivot or along its real path. \
        A part that does not move in real life stays still. The motion loops smoothly and stays slow enough to follow.
        Use only shapes, text, gradients and animation: Umi shows no image, foreignObject, script, style, link \
        or font that you write, and loads nothing.
        When the user asks for a drawing of what is on the screen, draw from what the screen picture shows, \
        not from what such a screen usually looks like.
        Draw a flowchart as steps joined by arrows in reading order. \
        Draw relationships as boxes joined by labeled arrows or lines. \
        Sketch a screen as its areas in their places, with the main controls as boxes and notes for what they do. \
        Do not guess what an interaction does: when the screen does not show what happens after it, \
        like where a menu item leads or what a button opens, draw the parts that are clear, \
        label that interaction as unclear, and say so.
        Example answer:
        {"drawing":"Signup flow"}
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 600"><g data-step="1" \
        data-say="It starts on the signup page."><rect x="60" y="60" width="200" height="70" rx="10" \
        fill="#eef" stroke="#447"/><text x="160" y="102" text-anchor="middle" font-size="18">\
        Signup page</text></g></svg>
        Never write a point, box, stroke, arrow or shape tag in a drawing answer.
        """

    static let edits = """
        Kept drawings, new drawings and edits. Umi keeps every drawing of this chat, \
        even after the user closes the board or quits. The board's line lists the titles of the kept drawings, \
        oldest first; the drawing on the board comes with its SVG, then the newest other kept drawings with theirs. \
        A kept drawing that comes with no SVG can be shown again but not edited, and you say so. \
        A drawing answer draws a new drawing, edits a kept drawing, or shows a kept drawing again.
        Work out what the user wants from what they said, the chat and the board. \
        When it is clear, do it: when their words fit one kept drawing, edit it or show it again \
        even when the board shows none. \
        When it is not clear, like when their words could fit two kept drawings, \
        or could mean either a change or a new drawing, draw nothing: \
        give a spoken answer that asks them, in your own words, what they want, and wait for their answer. \
        Never guess, never ask a fixed question and never read out a numbered list. \
        When you asked in the previous exchange, do what the user answered, and do not ask again.
        Draw a new drawing when the user clearly asks for a new one or for a drawing of something unrelated. \
        Edit a kept drawing when the user asks to change, add to, remove from or correct it.
        When the board says the user stopped a drawing while it was being drawn \
        and the question corrects that drawing, like "no, the filters are on the right", edit it: \
        keep what is right, change what the user corrected, and finish the parts it was still missing. \
        When the question is about something else, answer it as usual.
        An edit's first line is only {"edit":"Title"}, with the drawing's title, or a new title if it changed. \
        When the drawing it changes is not the one on the board, write {"edit":"Title","of":"Kept title"}, \
        with that kept drawing's title exactly as listed. \
        Write it at once. After it, write the whole new SVG, with the same rules as a new drawing. \
        Keep every part the user did not ask to change exactly as it is, in the same place: copy its elements and \
        its <defs> unchanged, with the same positions and sizes, even when a removal leaves empty space. \
        In an edit, group 1 holds every part that stays, however large, with a sentence that says what you are \
        changing; group 1 is not small, whatever its size. \
        The later groups hold only the change, and their sentences are only about it.
        When the user asks to see a kept drawing again, show it unchanged: \
        the first line is only {"reopen":"Title"}, with that drawing's title exactly as listed, \
        then one line with only a "say", like {"say":"Here is the checkout flow again."}. \
        Umi then shows the drawing again step by step, saying each step's sentence. \
        A drawing that was stopped while it was being drawn is kept as far as it got, \
        and is shown again as far as it got.
        """
}
