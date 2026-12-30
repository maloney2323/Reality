// A URL can appear in more than one obligation. The warrant/receipt reader
// supplies the original from its signed handoff, never from the request.
export function selectExactCaseCiScope(cases, event, ownerId, shiftId) {
 if(!/^work:[a-f0-9]{32}$/.test(event?.original_work_id??''))return [];
 const matches=cases.filter(x=>x?.existing_original_work_id===event.original_work_id&&
  x.source_ref===event.source_ref&&x.owner_id===ownerId&&x.shift_id===shiftId);
 return matches.length===1?matches:[];
}
