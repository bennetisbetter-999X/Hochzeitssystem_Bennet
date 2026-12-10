
'use strict';
(() => {
  const post=document.getElementById('state-post');
  const message=document.getElementById('state-post-text');
  let expiry;
  window.addEventListener('message',({data})=>{
    if(!data||typeof data.statePost!=='string')return;
    const value=data.statePost.trim();
    if(!value||value.length>512)return;
    if(!post.hidden&&message.textContent===value)return;
    clearTimeout(expiry);
    post.hidden=false;
    message.textContent=value;
    expiry=setTimeout(()=>{post.hidden=true;message.textContent='';},9000);
  });
})();
