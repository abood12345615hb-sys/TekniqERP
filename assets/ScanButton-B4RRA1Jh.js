import{c as s,j as t,aN as o,t as i,i as d}from"./index-K_rtRWeC-nav2.js";/**
 * @license lucide-react v0.441.0 - ISC
 *
 * This source code is licensed under the ISC license.
 * See the LICENSE file in the root directory of this source tree.
 */const h=s("ScanLine",[["path",{d:"M3 7V5a2 2 0 0 1 2-2h2",key:"aa7l1z"}],["path",{d:"M17 3h2a2 2 0 0 1 2 2v2",key:"4qcy5o"}],["path",{d:"M21 17v2a2 2 0 0 1-2 2h-2",key:"6vwrx8"}],["path",{d:"M7 21H5a2 2 0 0 1-2-2v-2",key:"ioqczr"}],["path",{d:"M7 12h10",key:"b7w52i"}]]);function b({onScan:n,title:e="مسح الباركود",className:c=""}){return t.jsx("button",{type:"button",title:e,"aria-label":e,className:`inline-flex shrink-0 items-center justify-center rounded-lg border border-cream-300 bg-surface px-3 text-brand-700 hover:bg-brand-50 active:bg-brand-100 ${c}`,onClick:async r=>{r.preventDefault(),r.stopPropagation();try{const a=await o(e);a&&n(a)}catch(a){i.error(d(a))}},children:t.jsx(h,{className:"h-5 w-5"})})}export{b as S};
