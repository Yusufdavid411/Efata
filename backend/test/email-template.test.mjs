import test from 'node:test';
import assert from 'node:assert/strict';
import {companyEmail} from '../lib/email-template.mjs';
test('official email includes logo, text alternative and escaped staff feedback',()=>{
 const result=companyEmail({title:'Verification update',message:'Please update your documents',note:'<script>alert(1)</script>'});
 assert.match(result.html,/cid:efata-logo/);
 assert.match(result.html,/&lt;script&gt;/);
 assert.doesNotMatch(result.html,/<script>/);
 assert.match(result.text,/EFATA Technologies/);
 assert.equal(result.attachments[0].content_id,'efata-logo');
});
