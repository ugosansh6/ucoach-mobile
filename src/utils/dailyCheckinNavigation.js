// Local check-in navigation only. Never grants authority to generate a workout.
export const CHECKIN_STEPS=['duration','location','equipment','readiness','focus','pain'];
export function initialCheckinNav(){return {active:0,revealed:0,completed:[]}}
export function openCheckinStep(nav,index){if(!Number.isInteger(index)||index<0||index>nav.revealed||index>=CHECKIN_STEPS.length||index===nav.active)return nav;return {...nav,active:index,completed:nav.completed.filter(i=>i!==index)}}
export function advanceCheckinStep(nav){if(nav.active>=CHECKIN_STEPS.length-1)return nav;const active=nav.active+1;return {...nav,active,revealed:Math.max(nav.revealed,active),completed:[...new Set([...nav.completed,nav.active])]}}
export function invalidateCheckinSteps(nav,indices){return {...nav,completed:nav.completed.filter(i=>!indices.includes(i))}}
export function firstIncompleteCheckinStep(nav){return CHECKIN_STEPS.slice(0,-1).findIndex((_,i)=>!nav.completed.includes(i))}
export function gotoRequiredCheckinStep(nav,index){if(!Number.isInteger(index)||index<0||index>=CHECKIN_STEPS.length)return nav;return {...nav,active:index,revealed:Math.max(nav.revealed,index),completed:nav.completed.filter(i=>i!==index)}}
