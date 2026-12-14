// Recorded answers for the public council records lookup (fn/property_lookup_core.ts), built from the live responses in the
// council research of 18 November 2026. Values marked "constructed" fill a gap the research did not record (a field it did not
// print, or a layer it did not query at that point); everything else is as the services returned it.
// makeFetch(scenario, opts) returns a fetch function that answers by URL, and records each URL it was asked for.
const ORC_UPDATE = 1794654000000; // 15 November 2026, NZ time (ORC's UpdateDate)
const feat = (...rows) => ({ features: rows.map(a => ({ attributes: a })) });
const NONE = { features: [] };

const SCENARIOS = {
  // Dunedin: 100 Gladstone Road (a commercial address used in the research)
  dunedin: {
    asked: '100 Gladstone Road, Dunedin',
    locator: { spatialReference: { wkid: 4326, latestWkid: 4326 }, candidates: [{ address: '100 Gladstone Road, Dalmore, Dunedin', location: { x: 170.516076, y: -45.8508 }, score: 100 }] },
    orc: feat({ VNZ: '26780/29604', PropertyID: 3022103, ValuationReference: '26780/29604', HouseNumber: 100, StreetName: 'Gladstone Rd', RatingAuthority: 'Dunedin City', LandValue: 570000, CapitalValue: 1160000, AnnualLevy: 688.09, CertificateOfTitle: '0/0/430432', LegalDescription: 'LOTS 8 10 11 DP 608', Rateable: 1, Hectares: 0.36594144, UpdateDate: ORC_UPDATE }),
    linz: feat({ valuation_reference: '26780-29604', legal_description: 'Lot 8 DP 608, Lot 10 DP 608, Lot 11 DP 608', title_no: '430431, 430432', title_type: 'Freehold', territorial_authority: 'Dunedin City', area: 3663.07 }),
    // DCC pads its strings with spaces (trimmed by the lookup); two rows: the same street name in Mosgiel too
    dccRates: feat(
      { Assessment_Number: '4029241   ', Formatted_address: '100 GLADSTONE RD, DUNEDIN    ', Diff_Category: 'Residential ', Land_Use: 'Residential  ', Land_Use_Descript: 'Residential : Multi Unit   ', Rateable_Value: 1110000, Rateable_Year: '2026-2027 ', Area_Ha: 0.3647, Total_rates: 8151.01, VGNumber: '26780-29604' },
      { Assessment_Number: '4011111', Formatted_address: '100 GLADSTONE RD NORTH, MOSGIEL', Rateable_Value: 640000, Rateable_Year: '2026-2027', Area_Ha: 0.08, Total_rates: 3900, VGNumber: '27000-11111' } /* constructed: the Mosgiel row's values */),
    dccZone: { 0: feat({ Zone: 'Residential', Sub_Zone: 'General Residential 1', Name: 'General Residential 1', Plan_Ref: 'Section 15, Residential' }) },
    dccHaz: {},
    hazards: {},
  },
  // South Dunedin hazards (research: liquefaction "Moderate to high", tsunami zone "Yellow"; the field names were not recorded,
  // so the attribute names here are constructed: the lookup reads any short text field, whatever it is called)
  dunedinHazards: null,
  // Waitaki: 20 Thames Street, Oamaru
  waitaki: {
    asked: '20 Thames Street, Oamaru',
    locator: { spatialReference: { wkid: 4326 }, candidates: [{ address: '20 Thames Street, Oamaru', location: { x: 170.9714, y: -45.0972 } /* constructed point */, score: 100 }] },
    orc: feat({ VNZ: '26280/29000', ValuationReference: '26280/29000', RatingAuthority: 'Waitaki', LandValue: 720000, CapitalValue: 2250000, AnnualLevy: 1201.5 /* constructed */, CertificateOfTitle: 'OT/13A/1386', LegalDescription: 'LOT 1 DP 21229', Hectares: 0.2071, UpdateDate: ORC_UPDATE }),
    linz: feat({ valuation_reference: '26280/29000', legal_description: 'Lot 1 DP 21229', title_no: 'OT13A/1386', title_type: 'Freehold', territorial_authority: 'Waitaki District', area: 2071 } /* constructed from the WDC and ORC records */),
    wdc: feat({ ASSESSMENT: 112719, TITLE: 'Lot: 1 DP: 21229', LAND_AREA: 0.2071, WARD: 'Oamaru', REGIONAL_CNCL: 'Otago', ADDRESS: '20 Thames Street, Oamaru 9400', VALUATION_NO: '26280/29000', LV: 720000, CV: 2250000, DATA_RELIABILITY: 'LINZ and Authority data joined nightly using LINZ SUI. Consult Authority for full information.', CERT_TITLE: 'OT13A/1386', Property_Details: 'https://opencitiesfrontend.waitaki.govt.nz/propertyrating?assessmentNo=112719' }),
    wdcZone: feat({ ZONE: 'BUS H', ZONE_DESC: 'BUSINESS H (HERITAGE) ZONE', ZONE_STATUS: 'ACTIVE' }),
    hazards: {},
  },
  // Clutha: 15 High Street, Balclutha (ORC's valuation reference for it is constructed to match the council's assessment number)
  clutha: {
    asked: '15 High Street, Balclutha',
    locator: { spatialReference: { wkid: 4326 }, candidates: [{ address: '15 High Street, Balclutha', location: { x: 169.7385, y: -46.2386 } /* constructed point */, score: 100 }] },
    orc: feat({ ValuationReference: '28702/47700', RatingAuthority: 'Clutha', LandValue: 115000, CapitalValue: 265000, AnnualLevy: 410.2 /* constructed */, CertificateOfTitle: 'OT/3B/126', LegalDescription: 'LOT 1 DP 11505', Hectares: 0.0726, UpdateDate: ORC_UPDATE }),
    linz: NONE,
    cdc: feat({ PROPERTY_ID: 303039, Assessment_Number: '2870247700', Address: '15 HIGH STREET', Suburb: 'BALCLUTHA', Legal_Description: 'LOT 1 DP 11505', Capital_Value: 265000, Land_Value: 115000, Hectares: 0.0726, Rates_Struck: 3905.06, Updated: 1755129600000 }),
    hazards: {},
  },
  // Central Otago: 26 Tarbert Street falls in the rating unit "24 Tarbert St" (research)
  centralOtago: {
    asked: '24 Tarbert Street, Alexandra',
    locator: { spatialReference: { wkid: 4326 }, candidates: [{ address: '24 Tarbert Street, Alexandra', location: { x: 169.3797, y: -45.2487 } /* constructed point */, score: 100 }] },
    orc: feat({ ValuationReference: '28522/05600', RatingAuthority: 'Central Otago', LandValue: 215000, CapitalValue: 510000, AnnualLevy: 520.75 /* constructed */, CertificateOfTitle: '0/0/313214', LegalDescription: 'Lot 1 DP 378132', Hectares: 0.0809 /* constructed */, UpdateDate: ORC_UPDATE }),
    linz: feat({ valuation_reference: '28522-05600', legal_description: 'Lot 1 DP 378132', title_no: '313214', title_type: 'Freehold', territorial_authority: 'Central Otago District', area: 809 } /* constructed from the ORC record */),
    hazards: {},
  },
  // a weak match: "15 Clyde Street, Balclutha" quietly fell back to "15 High Street, Balclutha" at 75.69 (research)
  weak: {
    asked: '15 Clyde Street, Balclutha',
    locator: { spatialReference: { wkid: 4326 }, candidates: [{ address: '15 High Street, Balclutha', location: { x: 169.7385, y: -46.2386 }, score: 75.69 }] },
  },
};
// Flats: "2/20 Thames Street" (constructed from the Oamaru record): two rating units at the point, flat 1 first in ORC's answer
SCENARIOS.units = Object.assign({}, SCENARIOS.waitaki, {
  asked: '2/20 Thames Street, Oamaru',
  locator: { spatialReference: { wkid: 4326 }, candidates: [{ address: '2/20 Thames Street, Oamaru', location: { x: 170.9714, y: -45.0972 }, score: 100 }] },
  orc: feat({ ValuationReference: '26280/29000A', RatingAuthority: 'Waitaki', CapitalValue: 410000, LandValue: 200000, CertificateOfTitle: 'OT1/1', LegalDescription: 'FLAT 1 DP 1', Hectares: 0.1, UpdateDate: ORC_UPDATE },
    { ValuationReference: '26280/29000B', RatingAuthority: 'Waitaki', CapitalValue: 690000, LandValue: 200000, CertificateOfTitle: 'OT1/2', LegalDescription: 'FLAT 2 DP 1', Hectares: 0.1, UpdateDate: ORC_UPDATE }),
  linz: feat({ valuation_reference: '26280/29000A', legal_description: 'Flat 1 DP 1', title_no: 'OT1/1', title_type: 'Cross lease', territorial_authority: 'Waitaki District', area: 1000 },
    { valuation_reference: '26280/29000B', legal_description: 'Flat 2 DP 1', title_no: 'OT1/2', title_type: 'Cross lease', territorial_authority: 'Waitaki District', area: 1000 }),
  // the council's rows carry no unit in their address here, so no certain match: Tim chooses
  wdc: feat({ VALUATION_NO: '26280/29000A', CV: 410000, LV: 200000, REGIONAL_CNCL: 'Otago', CERT_TITLE: 'OT1/1', TITLE: 'Flat 1 DP 1', ADDRESS: '20 Thames Street, Oamaru 9400', LAND_AREA: 0.1 },
    { VALUATION_NO: '26280/29000B', CV: 690000, LV: 200000, REGIONAL_CNCL: 'Otago', CERT_TITLE: 'OT1/2', TITLE: 'Flat 2 DP 1', ADDRESS: '20 Thames Street, Oamaru 9400', LAND_AREA: 0.1 }),
});
// the same, where the council's rows name each flat: a certain match on the typed unit
SCENARIOS.unitsNamed = Object.assign({}, SCENARIOS.units, {
  wdc: feat({ VALUATION_NO: '26280/29000A', CV: 410000, LV: 200000, REGIONAL_CNCL: 'Otago', CERT_TITLE: 'OT1/1', TITLE: 'Flat 1 DP 1', ADDRESS: '1/20 Thames Street, Oamaru 9400', LAND_AREA: 0.1 },
    { VALUATION_NO: '26280/29000B', CV: 690000, LV: 200000, REGIONAL_CNCL: 'Otago', CERT_TITLE: 'OT1/2', TITLE: 'Flat 2 DP 1', ADDRESS: '2/20 Thames Street, Oamaru 9400', LAND_AREA: 0.1 }),
});
// the same street name in two towns: two candidates with the same text at different points (constructed)
SCENARIOS.twoTowns = Object.assign({}, SCENARIOS.dunedin, {
  asked: '12 High Street',
  locator: { spatialReference: { wkid: 4326 }, candidates: [{ address: '12 High Street', location: { x: 170.5, y: -45.87 }, score: 100 }, { address: '12 High Street', location: { x: 169.74, y: -46.24 }, score: 100 }] },
  boundaries: { '170.5': feat({ Id: 'DCC', Name: 'Dunedin City' }), '169.74': feat({ Id: 'CDC', Name: 'Clutha District' }) },
  orc: feat({ ValuationReference: '28700/11111', HouseNumber: 12, StreetName: 'High St', RatingAuthority: 'Clutha', LandValue: 90000, CapitalValue: 240000, LegalDescription: 'LOT 3 DP 1234', Hectares: 0.08, UpdateDate: ORC_UPDATE }),
  linz: NONE,
});
// South Dunedin: the Dunedin record with ORC liquefaction and tsunami answers at the point
SCENARIOS.dunedinHazards = Object.assign({}, SCENARIOS.dunedin, {
  hazards: {
    Liquefaction_and_ground_class_Otago: { layers: [{ id: 65, name: 'Liquefaction vulnerability' }, { id: 66, name: 'Ground class' }], answers: { 65: feat({ OBJECTID: 7, Category: 'Moderate to high', Source: 'GNS Science report 2019/31', Disclaimer: 'This database is not a substitute for a Land Information Memorandum (LIM). A LIM may be obtained from the relevant local authority, which may hold further information.' }) } },
    TsunamiEvacuationZones: { layers: [{ id: 0, name: 'Tsunami evacuation zones' }], answers: { 0: feat({ OBJECTID: 3, Zone: 'Yellow' }) } },
  },
});

// ── the second way (15 Dec 2026): the regional council's address finder not answering, Dunedin addresses found by house number and
// street in the Dunedin City Council's rating records, placed by the council's own address finder. The rating rows below are as the
// council returned them from a browser in Dunedin on 15 Dec 2026 (padded strings kept); fields it was not asked for are left out.
// Invented (not recorded): Assessment_Number, Total_rates, Land_Use and Rateable_Year for rows other than 1 Wilkinson Street; the
// points for 25 Gourley Street, 22 MacLeod Avenue and 523 Pine Hill Road; the LINZ record (valuation reference, title, legal
// description, area); the 2GP zone; and the whole "5 Twin Street" scenario (two rating units at one address).
const DCC_ROWS = {
  '1 WILKINSON': feat({ OBJECTID: 101, Assessment_Number: 2014323, Formatted_address: '1 Wilkinson Street Dunedin                  ', Diff_Category: 'Residential', Land_Use: '91   ', Land_Use_Descript: 'Residential : Single Unit excluding bach      ', Rateable_Value: 530000, Rateable_Year: '2026-2027 ', Area_Ha: 0.0844, Total_rates: 3994.73, Assessment_ID: 14323, Property_ID: 5014323, VGNumber: '26780-59000   ' }),
  '25 GOURLEY': feat({ OBJECTID: 102, Formatted_address: '25 Gourley Street Dunedin            ', Rateable_Value: 680000, Rateable_Year: '2026-2027 ', Area_Ha: 0.0436, Total_rates: 4410.2, Property_ID: 5059653, VGNumber: '27500-71500    ' }),
  '523 PINE': feat({ OBJECTID: 103, Formatted_address: '523 Pine Hill Road Dunedin           ', Rateable_Value: 780000, Rateable_Year: '2026-2027 ', Area_Ha: 0.2023, Total_rates: 4980.5, Property_ID: 5011825, VGNumber: '26750-52500    ' }),
  '22 MACLEOD': feat({ OBJECTID: 104, Formatted_address: '22 MacLeod Avenue Dunedin            ', Rateable_Value: 1150000, Rateable_Year: '2026-2027 ', Area_Ha: 0.2, Total_rates: 6201.9, Property_ID: 5140129, VGNumber: '27841-52633    ' }),
  '20 THAMES': feat({ OBJECTID: 105, Formatted_address: '20 Thames Street Mosgiel             ', Land_Use_Descript: 'Residential : Multi Unit   ', Rateable_Value: 930000, Rateable_Year: '2026-2027 ', Area_Ha: 0.0971, Total_rates: 5320.4, Property_ID: 5056556, VGNumber: '28020-08500    ' }),
  '14B GLADSTONE': feat({ OBJECTID: 106, Formatted_address: '14B Gladstone Road Dunedin           ', Rateable_Value: 475000, Rateable_Year: '2026-2027 ', Area_Ha: 0.0845, Total_rates: 3601.1, Property_ID: 5116400, VGNumber: '26780-32500-B  ' }),
  '14 GLADSTONE': feat({ OBJECTID: 107, Formatted_address: '14 Gladstone Road Nth Mosgiel        ', Rateable_Value: 610000, Rateable_Year: '2026-2027 ', Area_Ha: 0.07, Total_rates: 3800, Property_ID: 5054699, VGNumber: '28010-01400    ' }),
  '5 TWIN': feat({ OBJECTID: 108, Formatted_address: '5 Twin Street Dunedin   ', Rateable_Value: 410000, Rateable_Year: '2026-2027', Area_Ha: 0.03, Total_rates: 2900, Property_ID: 5999001, VGNumber: '27000-10000-A' },
    { OBJECTID: 109, Formatted_address: '5 Twin Street Dunedin   ', Rateable_Value: 455000, Rateable_Year: '2026-2027', Area_Ha: 0.03, Total_rates: 3100, Property_ID: 5999002, VGNumber: '27000-10000-B' }),
  '10 ARDMORE': NONE,
  // (review, invented) a Dunedin street that shares its name with streets in other districts, and records with blanks
  '5 CAMP': feat({ OBJECTID: 110, Formatted_address: '5 Camp Street Dunedin   ', Rateable_Value: 999000, Rateable_Year: '2026-2027', Area_Ha: 0.05, Total_rates: 5000, Property_ID: 5000777, VGNumber: '27100-00500' }),
  '9 BLANKREF': feat({ OBJECTID: 111, Formatted_address: '9 Blankref Street Dunedin ', Rateable_Value: 400000, Rateable_Year: '2026-2027', Area_Ha: 0.05, Total_rates: 3000, Property_ID: 5000911, VGNumber: '   ' }),
  '9 BLANKID': feat({ OBJECTID: 112, Formatted_address: '9 Blankid Street Dunedin ', Rateable_Value: 400000, Rateable_Year: '2026-2027', Area_Ha: 0.05, Total_rates: 3000, Property_ID: null, VGNumber: '27100-00900' }),
};
const dccPoint = (address, id, x, y) => ({ spatialReference: { wkid: 4326, latestWkid: 4326 }, candidates: [{ address, location: { x, y }, score: 100, attributes: { PropertyID: id } }] });
// the council's address finder, by the SingleLine asked (lower case); anything else gets candidates: []
const DCC_LOCATOR = {
  '1 wilkinson street dunedin': { spatialReference: { wkid: 4326, latestWkid: 4326 }, candidates: [{ address: '1 Wilkinson Street Dunedin', location: { x: 170.517733791844, y: -45.844993138498 }, score: 100, attributes: { PropertyID: 5014323 } }] },
  '25 gourley street dunedin': dccPoint('25 Gourley Street Dunedin', 5059653, 170.4932, -45.8935),
  '22 macleod avenue dunedin': dccPoint('22 MacLeod Avenue Dunedin', 5140129, 170.4703, -45.8571),
  '523 pine hill road dunedin': dccPoint('523 Pine Hill Road Dunedin', 5011825, 170.5236, -45.8327),
  '20 thames street mosgiel': dccPoint('20 Thames Street Mosgiel', 5056556, 170.36064, -45.86942),
  '14b gladstone road dunedin': dccPoint('14B Gladstone Road Dunedin', 5116400, 170.51846, -45.85428),
  '14 gladstone road nth mosgiel': dccPoint('14 Gladstone Road Nth Mosgiel', 5054699, 170.3655, -45.8702),   // invented point
  '5 camp street dunedin': dccPoint('5 Camp Street Dunedin', 5000777, 170.505, -45.875),   // invented point
  '41 clyde street roseneath': dccPoint('41 Clyde Street Roseneath', 5058020, 170.60406, -45.82644),
  '15 view street warrington': dccPoint('15 View Street Warrington', 5132713, 170.59335, -45.71209),
  '5 twin street dunedin': { spatialReference: { wkid: 4326 }, candidates: [{ address: '5 Twin Street Dunedin', location: { x: 170.5, y: -45.86 }, score: 100, attributes: { PropertyID: 5999001 } }, { address: '5 Twin Street Dunedin', location: { x: 170.5001, y: -45.8601 }, score: 100, attributes: { PropertyID: 5999002 } }] },
};
SCENARIOS.dcc = {
  asked: '1 Wilkinson Street, Liberton',
  // the regional council's finder: only used when a test lets it answer (normally it is made to time out or fail)
  locator: { spatialReference: { wkid: 4326, latestWkid: 4326 }, candidates: [{ address: '1 Wilkinson Street, Liberton, Dunedin', location: { x: 170.5177, y: -45.845 }, score: 100 }] },
  orc: NONE,
  dccRatesBy: DCC_ROWS, dccLocator: DCC_LOCATOR,
  linz: feat({ valuation_reference: '26780/59000', legal_description: 'Lot 12 DP 4567', title_no: 'OT1B/234', title_type: 'Freehold', territorial_authority: 'Dunedin City', area: 846.2 }),
  dccZone: { 0: feat({ Zone: 'Residential', Sub_Zone: 'General Residential 1', Name: 'General Residential 1' }) },
  dccHaz: {},
  hazards: {},
};

function respond(body, status) {
  const text = typeof body === 'string' ? body : JSON.stringify(body);
  return { ok: (status || 200) >= 200 && (status || 200) < 300, status: status || 200, text: async () => text };
}

// opts.fail: list of URL fragments that fail (network), opts.slow: fragments that never answer (for the timeout),
// opts.delay: { fragment: ms } answers late, opts.http: { fragment: status }
function makeFetch(name, opts) {
  const s = SCENARIOS[name]; opts = opts || {}; const asked = [];
  const f = async (url) => {
    asked.push(url);
    for (const frag of opts.slow || []) if (url.includes(frag)) return new Promise(() => {});
    for (const [frag, ms] of Object.entries(opts.delay || {})) if (url.includes(frag)) await new Promise(r => setTimeout(r, ms));
    for (const frag of opts.fail || []) if (url.includes(frag)) throw new TypeError('fetch failed');
    for (const [frag, st] of Object.entries(opts.http || {})) if (url.includes(frag)) return respond({ error: { code: st } }, st);
    const u = new URL(url), p = u.pathname;
    if (p.endsWith('/GeocodeServer/suggest')) return respond({ suggestions: s && s.locator ? s.locator.candidates.map((c, i) => ({ text: c.address, magicKey: 'mk' + i })) : [] });
    if (p.endsWith('/PropertyLocator/GeocodeServer/findAddressCandidates')) return respond((s.dccLocator || {})[(u.searchParams.get('SingleLine') || '').toLowerCase()] || { spatialReference: { wkid: 4326, latestWkid: 4326 }, candidates: [] });
    if (p.endsWith('/findAddressCandidates')) return respond(s.locator);
    if (p.includes('/PropertyExternal/MapServer/0/query')) return respond(s.orc || NONE);
    if (p.includes('/LINZ_NZ_Property_Boundaries/FeatureServer/0/query')) return respond(s.linz || NONE);
    if (p.includes('/Otago_Boundaries/MapServer/3/query')) { const gx = (u.searchParams.get('geometry') || '').split(',')[0]; return respond((s.boundaries || {})[String(+gx)] || NONE); }
    if (p.includes('/Public/Rates/FeatureServer/0/query')) { const w = u.searchParams.get('where') || '';
      if (s.dccRatesBy) { const m2 = w.match(/^Formatted_address LIKE '(.+)%'$/); return respond((m2 && s.dccRatesBy[m2[1]]) || NONE); }
      return respond(/^Formatted_address LIKE '100 GLADSTONE%'$/.test(w) ? s.dccRates : NONE); }
    let m = p.match(/SecondGenerationPlan_Zones\/MapServer\/(\d+)\/query/); if (m) return respond((s.dccZone || {})[m[1]] || NONE);
    m = p.match(/SecondGenerationPlan_OverlayZones\/MapServer\/(\d+)\/query/); if (m) return respond((s.dccHaz || {})[m[1]] || NONE);
    if (p.includes('/WDC_PARCELS_view/FeatureServer/0/query')) return respond(s.wdc || NONE);
    if (p.includes('/WDC_ODP_Zone_WFL1/FeatureServer/7/query')) return respond(s.wdcZone || NONE);
    if (p.includes('/PropertyPublic/MapServer/0/query')) return respond(s.cdc || NONE);
    if (p.includes('/Land_Parcels_and_Properties_Data/FeatureServer/0/query')) return respond(s.qldc || NONE);
    m = p.match(/\/rest\/services\/([^/]+)\/FeatureServer$/); if (m && u.hostname === 'services6.arcgis.com') { const h = (s.hazards || {})[m[1]]; return respond({ layers: h ? h.layers : [{ id: 0, name: m[1] }] }); }
    m = p.match(/\/rest\/services\/([^/]+)\/FeatureServer\/(\d+)\/query$/); if (m && u.hostname === 'services6.arcgis.com') { const h = (s.hazards || {})[m[1]]; return respond(h && h.answers[m[2]] || NONE); }
    if (u.searchParams.get('f') === 'json') return respond({ currentVersion: 11.1 });
    return respond({ error: { code: 404, message: 'not in fixtures' } }, 404);
  };
  f.asked = asked;
  return f;
}
module.exports = { SCENARIOS, makeFetch };
