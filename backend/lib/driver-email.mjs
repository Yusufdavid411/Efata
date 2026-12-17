import {companyEmail} from './email-template.mjs';
export async function sendDriverReviewEmail(to,status,note='') {
 const {EFATA_RESEND_API_KEY:key,EFATA_EMAIL_FROM:configuredFrom}=process.env;
 if(!key||!configuredFrom||!to)return;
 const address=configuredFrom.match(/<([^>]+)>/)?.[1]??configuredFrom;
 const correction=['rejected','incomplete'].includes(status);
 const title=status==='approved'?'Your driver account is approved':correction?'Your driver application needs an update':status==='suspended'?'Your driver account needs attention':'We received your driver documents';
 const message=status==='approved'?'Your verification is complete. Open EFATA to go online and receive eligible jobs.':correction?'Open Profile → Driver verification to review the feedback, correct your details and submit them again. You can sign in while corrections are pending.':status==='suspended'?'Your driver access is currently suspended. Contact EFATA support for assistance.':'Your documents are safely submitted for staff review. You will receive another update when a decision is made.';
 try{
  const response=await fetch('https://api.resend.com/emails',{method:'POST',redirect:'error',signal:AbortSignal.timeout(5000),
   headers:{Authorization:'Bearer '+key,'Content-Type':'application/json'},
   body:JSON.stringify({from:`EFATA Technologies <${address}>`,to:[to],subject:`EFATA | ${title}`,...companyEmail({title,message,note:correction?note:'',action:correction?'Review verification':'Open EFATA'})})});
  await response.body?.cancel();if(!response.ok)console.warn('Driver email rejected',response.status);
 }catch{console.warn('Driver email unavailable');}
}
