the enroll page: a fresh challenge and the script that asks the browser to make a passkey!
Read log.t
Read issue-challenge.t
Open f-token.json
Store enroll-challenge.json
Open auth-nothing.json
Add <span id="challenge" hidden>
Store enroll-page.json
Open enroll-challenge.json
Join words with space
Open enroll-page.json
Take answer
Add </span><p><button id="enrollbutton" type="button">Create a passkey</button></p><p id="enrollmessage"></p><form id="enrollform" action="/enroll-verify" method="post"><input type="hidden" name="clientDataJSON"><input type="hidden" name="attestationObject"></form><script>
Add function b64url(buf){var s="";var b=new Uint8Array(buf);for(var i=0;i<b.length;i++){s+=String.fromCharCode(b[i]);}return btoa(s).replace(/\+/g,"-").replace(/\//g,"_").replace(/=/g,"");}
Add function ub64url(s){s=s.replace(/-/g,"+").replace(/_/g,"/");while(s.length%4){s+="=";}var bin=atob(s);var b=new Uint8Array(bin.length);for(var i=0;i<bin.length;i++){b[i]=bin.charCodeAt(i);}return b;}
Add function enrollfail(m){document.getElementById("enrollmessage").textContent=m;}
Add document.getElementById("enrollbutton").addEventListener("click",function(){
Add if(!window.PublicKeyCredential){enrollfail("This browser does not support passkeys.");return;}
Add var challenge=document.getElementById("challenge").textContent.trim();
Add navigator.credentials.create({publicKey:{challenge:ub64url(challenge),rp:{name:"Fake drugs registry",id:"fakedrugdealsregistry.6crl.com"},user:{id:new Uint8Array([1]),name:"alethey",displayName:"Alethey"},pubKeyCredParams:[{type:"public-key",alg:-7}],authenticatorSelection:{userVerification:"preferred"},timeout:60000}}).then(function(cred){
Add var f=document.getElementById("enrollform");
Add f.elements.namedItem("clientDataJSON").value=b64url(cred.response.clientDataJSON);
Add f.elements.namedItem("attestationObject").value=b64url(cred.response.attestationObject);
Add f.submit();
Add }).catch(function(e){enrollfail("Enrollment failed: "+e.message);});
Add });
Add </script>
Join words with space
Add </head><body><header><h1>Enroll a passkey</h1></header><main><p>Create the passkey for this registry, once.</p><p>
Read style.t
Add <html><head><title>Enroll a passkey: fake drugs registry</title>
Reverse
Add </p></main></body></html>
Join words with space
