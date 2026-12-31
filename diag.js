await new Promise(r=>setTimeout(r,3000));
const el=document.querySelector('.cm-content');
const ed=document.querySelector('.cm-editor');
const ta=document.querySelector('textarea');
return JSON.stringify({cm:!!el,ed:!!ed,ta:!!ta,ce:[...document.querySelectorAll('[contenteditable=true]')].length,cmView: el&&!!el.cmView});
