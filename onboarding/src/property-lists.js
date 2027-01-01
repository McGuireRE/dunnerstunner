/* The tap lists, from Tim's own "McGuire Property Description (Appendix D)" and his Agency Agreement's "Marketing Development,
   Appendix F" (Tim, 27 November 2026). One shared file: the First visit uses them now; the property profile, the appraisal, the
   agency agreement and the listing read the same lists, so each thing is entered once. Tim's own additions are kept in the database
   (tap_list_extras, migration 031) and added to these at run time. No page or database code here, so the tests can load it on its own.
   NZ English; "Saint Clair", never the short form. */
(function (root) {
  'use strict';
  // the rooms ready to tap, and the extra spaces from Appendix D. [base key, label, habitable]: a habitable room gets Tim's call
  // (bedroom, study, office, living, studio, sleepout, flexible room); service rooms don't.
  const ROOMS = [
    ['living', 'Living', 1], ['dining', 'Dining', 1], ['kitchen', 'Kitchen', 0], ['bedroom', 'Bedroom', 1], ['bathroom', 'Bathroom', 0],
    ['ensuite', 'Ensuite', 0], ['toilet', 'Toilet', 0], ['laundry', 'Laundry', 0], ['garage', 'Garage', 0],
  ];
  const EXTRA_ROOMS = [
    ['study', 'Study', 1], ['sleepout', 'Sleepout', 1], ['rumpus', 'Rumpus', 1], ['studio', 'Studio', 1], ['flat', 'Flat', 1], ['workshop', 'Workshop', 0],
    ['gym', 'Gym', 1], ['conservatory', 'Conservatory or sunroom', 1], ['guest_house', 'Guest house', 1], ['games_room', 'Games room', 1], ['cinema', 'Cinema', 1],
    ['storage', 'Storage', 0], ['attic', 'Attic', 1], ['other', 'Other space', 1],
  ];
  // Facts flow (Tim, 4 December 2026: "start with room, and then choose what sort ... with the most common room types most accessible/up
  // the top"; open plan beside separate living, or both). One list of every sort: [base key, label, habitable, his call it makes, common].
  // Picking the sort is his call (answer 1): a sort with a call sends it as tim_class, so "Bedroom" counts as a bedroom with no second tap.
  // The database counts the rooms with the same keys (057: fv_room_counts_map, fv_room_extra_map).
  const ROOM_SORTS = [
    ['bedroom', 'Bedroom', 1, 'bedroom', 1], ['bathroom', 'Bathroom', 0, '', 1], ['living', 'Living', 1, 'living', 1], ['kitchen', 'Kitchen', 0, '', 1],
    ['open_plan', 'Open plan kitchen, dining and living', 1, 'living', 1], ['dining', 'Dining', 1, '', 1], ['ensuite', 'Ensuite', 0, '', 1],
    ['toilet', 'Toilet', 0, '', 1], ['laundry', 'Laundry', 0, '', 1], ['garage', 'Garage', 0, '', 1], ['study', 'Study', 1, 'study', 1],
    ['attic', 'Attic', 1, '', 0], ['basement', 'Basement', 0, '', 0], ['cellar', 'Cellar', 0, '', 0], ['cinema', 'Cinema', 1, '', 0],
    ['conservatory', 'Conservatory or sunroom', 1, '', 0], ['family_room', 'Family room', 1, 'living', 0], ['flat', 'Flat', 1, '', 0],
    ['games_room', 'Games room', 1, '', 0], ['guest_house', 'Guest house', 1, '', 0], ['gym', 'Gym', 1, '', 0], ['hallway', 'Hallway or entry', 0, '', 0],
    ['library', 'Library', 1, '', 0], ['lounge', 'Lounge', 1, 'living', 0], ['media_room', 'Media room', 1, '', 0], ['mudroom', 'Mudroom', 0, '', 0],
    ['nursery', 'Nursery', 1, '', 0], ['office', 'Office', 1, 'office', 0], ['rumpus', 'Rumpus', 1, '', 0], ['sauna', 'Sauna', 0, '', 0],
    ['scullery', 'Scullery', 0, '', 0], ['sleepout', 'Sleepout', 1, 'sleepout', 0], ['storage', 'Storage', 0, '', 0], ['studio', 'Studio', 1, 'studio', 0],
    ['wine_cellar', 'Wine cellar', 0, '', 0], ['workshop', 'Workshop', 0, '', 0],
  ];
  // a room from before Facts flow keeps its sort: every base ever tapped is in ROOM_SORTS, plus 'other' (a name he typed)
  const roomSort = base => ROOM_SORTS.find(s => s[0] === base) || [base, base === 'other' ? 'Something else' : base, 1, '', 0];
  // which rooms make which count, and a room's sort as the extra space it is (the same as the database's, 057)
  const ROOM_COUNTS = { pBath: ['bathroom'], ensuites: ['ensuite'], toilets: ['toilet'], living_dining: ['living', 'dining', 'family_room', 'lounge', 'open_plan'] };
  const ROOM_EXTRAS = { flat: 'Flat', conservatory: 'Conservatory or sunroom', guest_house: 'Guest house', study: 'Study', gym: 'Gym', workshop: 'Workshop',
    rumpus: 'Rumpus', sleepout: 'Sleepout', sauna: 'Sauna', cinema: 'Cinema', games_room: 'Games room', studio: 'Studio', storage: 'Storage', attic: 'Attic',
    office: 'Office', library: 'Library', media_room: 'Media room', basement: 'Basement', cellar: 'Cellar', wine_cellar: 'Wine cellar' };
  // the counts the rooms work out, so the page shows what the profile will say
  const ROOM_DERIVED = ['pBath', 'ensuites', 'toilets', 'living_dining', 'garaging', 'extra_spaces'];
  // what Tim calls a room: his judgement alone; the bedroom count comes only from these
  const ROOM_CLASSES = [['bedroom', 'Bedroom'], ['study', 'Study'], ['office', 'Office'], ['living', 'Living'], ['studio', 'Studio'], ['sleepout', 'Sleepout'], ['flexible', 'Flexible room']];
  // features to tap in a room
  const ROOM_FEATURES = ['Built-in wardrobe', 'Walk-in wardrobe', 'Heat pump', 'Woodburner', 'Fireplace', 'Panel heater', 'Underfloor heating', 'Heated towel rail',
    'Ceiling fan', 'Ventilation', 'Double glazing', 'Skylight', 'Ranch slider', 'French doors', 'Bay window', 'Window seat', 'Feature wall', 'High stud',
    'Exposed beams', 'Native timber floors', 'Carpet', 'Tiles', 'Vinyl', 'Polished concrete', 'Island bench', 'Butler\'s pantry', 'Walk-in pantry',
    'Breakfast bar', 'Gas hob', 'Induction hob', 'Double oven', 'Dishwasher', 'Shower over bath', 'Walk-in shower', 'Separate bath', 'Double vanity',
    'Storage', 'Built-in shelving', 'Sea views', 'Harbour views', 'Sun all day', 'Access to deck', 'Access to garden', 'Internal access', 'Workbench', 'Mezzanine'];

  // the property-level tap lists, each a fact on the property profile (profile_keys, migrations 028 and 031). kind: one (one choice),
  // many (any number), count (a number), chattels (any number, each with a count)
  const PROPERTY_TYPES = ['House', 'Apartment', 'Unit', 'Townhouse', 'Terrace', 'Duplex', 'Studio', 'Home and income', 'Lifestyle', 'Acreage', 'Farmlet', 'Farm',
    'Block of units', 'Section', 'Commercial: retail', 'Commercial: office', 'Commercial: industrial', 'Commercial: hospitality'];
  const TENURE = ['Freehold', 'Leasehold', 'Cross-lease', 'Unit title', 'Company share'];
  const CLADDING = ['Weatherboard', 'Brick', 'Stone', 'Roughcast', 'Plaster', 'Fibre cement', 'Linea', 'Board and batten', 'Corrugated iron', 'Cedar', 'Block', 'Monolithic', 'Mixed'];
  const ROOFING = ['Corrugated iron', 'Long run', 'Coloursteel', 'Concrete tiles', 'Clay tiles', 'Decramastic', 'Slate', 'Membrane', 'Butynol', 'Shingles'];
  const INSULATION = ['Ceiling', 'Underfloor', 'Walls', 'Partial', 'None seen', 'Unknown'];
  const FLOORING = ['Carpet', 'Native timber', 'Engineered timber', 'Laminate', 'Tiles', 'Vinyl', 'Polished concrete', 'Cork'];
  const GLAZING = ['Single', 'Double', 'Triple', 'Thermal break', 'Retrofit double', 'Mixed'];
  const LEVELS = ['Single level', 'Two levels', 'Three levels', 'Split level', 'Basement'];
  const EXTRA_SPACES = ['Flat', 'Conservatory or sunroom', 'Guest house', 'Study', 'Gym', 'Workshop', 'Rumpus', 'Sleepout', 'Pool', 'Sauna', 'Carport', 'Cinema',
    'Games room', 'Studio', 'Storage', 'Attic', 'Office', 'Library', 'Media room', 'Basement', 'Cellar', 'Wine cellar'];
  const STANDARD_CHATTELS = ['Stove', 'Rangehood', 'Oven', 'Cooktop', 'Dishwasher', 'Waste disposal', 'Light fittings', 'Smoke detectors', 'Alarm', 'Heated towel rails',
    'Heat pumps', 'Garage door remote', 'Fixed floor coverings', 'Extractor fan', 'Shed', 'Blinds', 'Curtains', 'Drapes'];
  const FEATURED_CHATTELS = ['Air conditioning', 'Broadband modem', 'Clothesline', 'Door monitor', 'Doorbell', 'Ducted heat pump', 'Electric gate', 'EV charger',
    'Fountain', 'Fire pit', 'Free-standing wardrobe', 'Freezer', 'Gas hob', 'Gas hot water', 'Glasshouse', 'Greenhouse', 'Heated floors', 'Heat lamp',
    'Hot water heat pump', 'Intercom', 'Outdoor fire', 'Pizza oven', 'Play equipment', 'Playhouse', 'Pool heating', 'Pool pump', 'Power wall', 'Refrigerator',
    'Satellite dish', 'Sauna', 'Security cameras', 'Security lights', 'Solar panels', 'Spa pool', 'Sheds', 'Sprinklers', 'Televisions', 'TV aerial',
    'Trampoline', 'Treehouse', 'Vacuum system', 'Ventilation system', 'Aviary or coop', 'Kennel', 'Water tank', 'Wind turbine', 'Woodburner', 'Coal burner'];
  const OUTDOOR = ['Drive-on access', 'Deck', 'Balcony', 'Patio', 'Courtyard', 'Fully fenced', 'Hedges', 'Pond', 'Dam', 'Stream', 'Beach', 'Boat ramp'];
  const OUTLOOK = ['City views', 'CBD views', 'Harbour views', 'Park views', 'Nature views', 'Valley views', 'Beach views', 'Sea views', 'Mountain views', 'Hill views',
    'Rural views', 'River views'];
  // [profile key, heading, kind, list]. pBed is never here: bedrooms come only from Tim's call on each room.
  const FACTS = [
    ['pType', 'Property type', 'one', PROPERTY_TYPES], ['title_type', 'Tenure', 'one', TENURE],
    ['dwellings', 'Dwellings', 'count'], ['living_dining', 'Living and dining areas', 'count'], ['pBath', 'Bathrooms', 'count'], ['ensuites', 'Ensuites', 'count'],
    ['toilets', 'Toilets', 'count'], ['garaging', 'Garaging (cars)', 'count'], ['parking_spaces', 'Parking spaces', 'count'],
    ['cladding', 'Cladding', 'many', CLADDING], ['roofing', 'Roofing', 'many', ROOFING], ['insulation', 'Insulation', 'many', INSULATION],
    ['flooring', 'Flooring', 'many', FLOORING], ['glazing', 'Glazing', 'many', GLAZING], ['levels', 'Levels', 'one', LEVELS],
    ['extra_spaces', 'Extra spaces', 'many', EXTRA_SPACES],
    ['chattels_std', 'Standard chattels', 'chattels', STANDARD_CHATTELS], ['chattels_featured', 'Featured chattels', 'chattels', FEATURED_CHATTELS],
    ['chattels_removed', 'Chattels to be removed before settlement', 'many', STANDARD_CHATTELS.concat(FEATURED_CHATTELS)],
    ['outdoor', 'Outdoor features', 'many', OUTDOOR], ['outlook', 'Outlook', 'many', OUTLOOK],
  ];
  // groups for the page, in Tim's order
  const FACT_GROUPS = [['The property', ['pType', 'title_type']], ['Counts', ['dwellings', 'living_dining', 'pBath', 'ensuites', 'toilets', 'garaging', 'parking_spaces']],
    ['Build', ['cladding', 'roofing', 'insulation', 'flooring', 'glazing', 'levels']], ['Extra spaces', ['extra_spaces']],
    ['Chattels', ['chattels_std', 'chattels_featured', 'chattels_removed']], ['Outdoors and outlook', ['outdoor', 'outlook']]];

  // the ideal buyers page (Appendix F): their story, then the ideal buyers, then "ideal for" tags. Keys are the question bank's.
  const STORY = [['story_bought', 'When did you buy, and what drew you to it?'], ['story_surprised', 'What surprised you when you moved in?'],
    ['story_setting', 'What do you appreciate about the setting and outlook?'], ['story_layout', 'What do you appreciate about the layout and spaces?'],
    ['story_location', 'What do you appreciate about the location and amenities?'], ['story_use', 'How do you use the property, and what else could it be used for?']];
  const IDEAL_BUYER = [['ib_stage', 'Age or stage of life'], ['ib_pets', 'Pets'], ['ib_hobbies', 'Hobbies'], ['ib_children', 'Children and their ages'],
    ['ib_mobility', 'Mobility or fitness'], ['ib_vehicles', 'Vehicles'], ['ib_leanings', 'Sociopolitical leanings'], ['ib_situation', 'Current situation (for example transferring, downsizing)']];
  const IDEAL_FOR = ['Growing families', 'Elderly and infirm', 'Students', 'Young families', 'First home buyers', 'Multigenerational', 'Multiple families', 'Investors',
    'Young couples', 'Tradespeople', 'Developers', 'Retirees', 'Carefree, lock and leave', 'Outdoors types', 'Nature lovers', 'Gardeners', 'Artists and creators',
    'Pet lovers', 'Sporty and fitness', 'Car enthusiasts', 'Farmers', 'Self-sufficient', 'Off-gridders', 'Hunters', 'Surfers and boaties', 'Dirt bikers and BMX',
    'Work from homers', 'Entertainers', 'Diplomats', 'Executives', 'Horse lovers', 'Hosts and B&B operators', 'Mechanics', 'Performers and dancers',
    'Luxury and sports cars'];

  // 066: the reason chips on an appraisal's comparables (Tim, 16 December 2026: "balloons/chips to tap"). They describe the OTHER home,
  // never the vendors' own: what lifted it, and what held it back. Stored on the comparable as these labels (compare_lifted,
  // compare_held); his own added chips join them the way every tap list grows. Never shown to a vendor.
  const COMP_LIFTED = ['Superior presentation', 'Renovated kitchen', 'Renovated bathroom', 'Sunny or sheltered', 'Indoor-outdoor flow', 'Garage, sleepout, extras',
    'Superior location', 'Views', 'Outdoor living'];
  const COMP_HELD = ['Access', 'Steep driveway', 'Dilapidation (kitchen, bathroom)', 'Dated or original', 'Unusual spaces or rooms', 'Too little living for the bedrooms',
    'Parking', 'Building issues', 'Consenting issues', 'Drainage issues'];

  // 101: the contact chips (Tim, 17 December 2026, storyboard answered "yes"): how he met someone, who they are, and where things stand.
  // Saved as tags. The four "who" chips decide where the person is saved ("Might sell" is a lead; Tim, 21 December: "Buyer" is a person,
  // never a lead), so they can't be hidden; a "who" chip of his own saves a person, as "Just met" does.
  const MET_HOW = ['Door knock', 'Open home', 'Event', 'Phone call', 'Portal enquiry', 'Someone told me', 'Spotted online'];
  const MET_WHO = ['Might sell', 'Buyer', 'Neighbour', 'Just met'];
  const MET_SIT = ['Not selling now', 'In a year or two', 'Downsizing', 'Renting it out', 'Wants an appraisal', 'Watching the market', 'Happy to get updates', 'Call back'];

  // the name a fact's list goes by in tap_list_extras: its profile key, but for pType, because the table takes small letters only
  const LIST_OF = { pType: 'property_type' }, listOf = k => LIST_OF[k] || k;
  // every list that Tim can add his own items to, by name (tap_list_extras.list)
  const LISTS = { room_features: ROOM_FEATURES, ideal_for: IDEAL_FOR, comp_lifted: COMP_LIFTED, comp_held: COMP_HELD, met_how: MET_HOW, met_who: MET_WHO, met_sit: MET_SIT };
  FACTS.forEach(f => { if (f[3]) LISTS[listOf(f[0])] = f[3]; });

  root.PLISTS = { ROOMS, EXTRA_ROOMS, ROOM_SORTS, roomSort, ROOM_COUNTS, ROOM_EXTRAS, ROOM_DERIVED, ROOM_CLASSES, ROOM_FEATURES, FACTS, FACT_GROUPS, STORY, IDEAL_BUYER, IDEAL_FOR, LISTS, listOf,
    COMP_LIFTED, COMP_HELD, MET_HOW, MET_WHO, MET_SIT, PROPERTY_TYPES, TENURE, STANDARD_CHATTELS, FEATURED_CHATTELS, OUTDOOR, OUTLOOK };
})(typeof window !== 'undefined' ? window : globalThis);
