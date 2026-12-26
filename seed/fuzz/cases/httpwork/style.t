the shared style for every registry page: one calm look, a
system font, dark text on a light background, cards with a soft
border and radius, a styled search box, button, and form. no
javascript, no separate file, no outside resources. to include
it on a page, after joining the page rows, add the body-opening
part first, then read this file, then add the head-opening part,
then reverse as usual: the reverse puts the three head pieces
in order, head, style, body, so the style lands inside head!
Add <style>body{font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;line-height:1.6;color:#222;background:#f7f5f0;margin:0;padding:0 1rem 2rem}header,main{max-width:40rem;margin:0 auto}header{padding:1.5rem 0 .5rem;border-bottom:2px solid #2e7d6b}h1{font-size:1.8rem;color:#2e7d6b;margin:0}h2{color:#2e7d6b}form{margin:1rem 0}label{display:block;margin:.75rem 0}input[type=text]{padding:.5rem .75rem;border:1px solid #ccc;border-radius:6px;font-size:1rem;width:16rem;max-width:100%}input[type=submit]{padding:.5rem 1rem;border:0;border-radius:6px;background:#2e7d6b;color:#fff;font-size:1rem;cursor:pointer}.dealers p,.reports p{background:#fff;border:1px solid #ddd;border-radius:8px;padding:.75rem 1rem;margin:.5rem 0}a{color:#2e7d6b}</style>
