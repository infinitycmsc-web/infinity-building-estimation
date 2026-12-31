const ed=document.querySelector('.cm-editor');
const ce=document.querySelector('.cm-content');
const props=e=>Object.keys(e).concat(Object.getOwnPropertyNames(e)).filter((v,i,a)=>a.indexOf(v)===i).slice(0,30);
return JSON.stringify({ed:props(ed),ce:props(ce),edProto:Object.getOwnPropertyNames(Object.getPrototypeOf(ed)).slice(0,20)});
