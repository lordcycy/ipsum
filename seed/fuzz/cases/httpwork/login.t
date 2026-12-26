the login page: a fresh challenge and the script that asks the passkey to answer it!
Read log.t
Read issue-challenge.t
Open f-token.json
Store login-challenge.json
Open auth-nothing.json
Add <span id="challenge" hidden>
Store login-page.json
Open login-challenge.json
Join words with space
Open login-page.json
Take answer
Add </span><p><button id="loginbutton" type="button">Sign in with passkey</button></p><p id="loginmessage"></p><form id="loginform" action="/login-verify" method="post"><input type="hidden" name="credentialId"><input type="hidden" name="clientDataJSON"><input type="hidden" name="authenticatorData"><input type="hidden" name="signature"></form><script>
Add function b64url(buf){var s="";var b=new Uint8Array(buf);for(var i=0;i<b.length;i++){s+=String.fromCharCode(b[i]);}return btoa(s).replace(/\+/g,"-").replace(/\//g,"_").replace(/=/g,"");}
Add function ub64url(s){s=s.replace(/-/g,"+").replace(/_/g,"/");while(s.length%4){s+="=";}var bin=atob(s);var b=new Uint8Array(bin.length);for(var i=0;i<bin.length;i++){b[i]=bin.charCodeAt(i);}return b;}
Add function loginfail(m){document.getElementById("loginmessage").textContent=m;}
Add document.getElementById("loginbutton").addEventListener("click",function(){
Add if(!window.PublicKeyCredential){loginfail("This browser does not support passkeys.");return;}
Add var challenge=document.getElementById("challenge").textContent.trim();
Add navigator.credentials.get({publicKey:{challenge:ub64url(challenge),rpId:"fakedrugdealsregistry.6crl.com",userVerification:"preferred",timeout:60000}}).then(function(cred){
Add var f=document.getElementById("loginform");
Add f.elements.namedItem("credentialId").value=b64url(cred.rawId);
Add f.elements.namedItem("clientDataJSON").value=b64url(cred.response.clientDataJSON);
Add f.elements.namedItem("authenticatorData").value=b64url(cred.response.authenticatorData);
Add f.elements.namedItem("signature").value=b64url(cred.response.signature);
Add f.submit();
Add }).catch(function(e){loginfail("Sign-in failed: "+e.message);});
Add });
Add </script>
Join words with space
Add </head><body><header><h1>Sign in</h1></header><main><p>Sign in with your passkey.</p><p>
Read style.t
Add <html><head><title>Sign in: fake drugs registry</title>
Reverse
Add </p></main></body></html>
Join words with space
