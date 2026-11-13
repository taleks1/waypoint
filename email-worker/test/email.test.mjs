import { test } from 'node:test';
import assert from 'node:assert/strict';
import { buildEmails, authorized, decodeFields } from '../src/index.mjs';

const trip = {
  "userId": "owner",
  "ownerName": "Elena",
  "ownerEmail": "elena@example.com",
  "destination": "Paris, France",
  "city": "Paris",
  "budgetMembers": [
    {
      "id": "ana",
      "name": "Ana Petrova",
      "email": "ana@example.com"
    }
  ],
  "collaboratorIds": [
    "friend"
  ],
  "collaborators": {
    "friend": {
      "name": "Marko",
      "email": "marko@example.com",
      "role": "edit"
    }
  },
  "tripmateAccess": "edit",
  "expenseAccess": "edit"
};
const expense = {
  "title": "Dinner in Paris",
  "amount": 30,
  "currency": "EUR",
  "paidByMemberId": "owner",
  "splitMemberIds": [
    "owner",
    "ana",
    "friend"
  ]
};
const claims = {
  "sub": "owner",
  "name": "Elena",
  "email": "elena@example.com",
  "email_verified": true
};
const drafts = (data = expense, roster = trip, sender = claims) => buildEmails(roster,data,sender,'Waypoint <test@example.com>');

test('one private email, exact share, correct payer and reply-to', () => {
 const [email] = drafts();
 assert.equal(drafts().length,1);
 assert.deepEqual(email.to,['ana@example.com']);
 assert.match(email.text,/Your share: €10.00/);
 assert.match(email.text,/Total amount: €30.00/);
 assert.match(email.text,/I covered the expense/);
 assert.equal(email.reply_to,'elena@example.com');
});
test('cent rounding and a different payer', () => {
 const [email] = drafts({...expense, amount:10, paidByMemberId:'friend'});
 assert.match(email.text,/Your share: €3.33/);
 assert.match(email.text,/payable to Marko/);
});
test('settled, payer, unselected, linked and unknown participants excluded', () => {
 assert.deepEqual(drafts({...expense,settledMemberIds:['ana']}),[]);
 assert.deepEqual(drafts({...expense,paidByMemberId:'ana'}),[]);
 assert.deepEqual(drafts({...expense,splitMemberIds:['owner','friend']}),[]);
 assert.deepEqual(drafts({...expense,splitMemberIds:['owner','ana','unknown']}),[]);
 assert.deepEqual(drafts(expense,{...trip,collaborators:{...trip.collaborators,anaUid:{email:'ANA@example.com'}}}),[]);
});
test('owner and authorized editor only', () => {
 assert.equal(authorized(trip,claims),true);
 assert.equal(authorized(trip,{sub:'friend'}),true);
 assert.equal(authorized({...trip,expenseAccess:'view'},{sub:'friend'}),false);
 assert.equal(authorized(trip,{sub:'unknown'}),false);
});
test('Firestore REST value decoding', () => {
 assert.deepEqual(decodeFields({amount:{doubleValue:30},ids:{arrayValue:{values:[{stringValue:'ana'}]}},count:{integerValue:'3'}}),{amount:30,ids:['ana'],count:3});
});
