// The names of extra items a seller may see (shown) and the ones held back because they read like a price, or can't be told apart from one
// (held): 086 campaign_extra_priced. One list for the database's rule (campaign-rollback.js writes it into the block) and the mock's
// (campaign-extras.test.js). An amount that could be either is held back: Tim is told, and changing the name shows it. Invented items only.
// The first list in each is what the reviews and the pages' own examples named; the rest are everyday ones, and the same words around a price.
module.exports = {
  shown: ['Second signboard', '300 letterbox flyers', 'Sign 1200 x 900 mm', '360 tour', '4K video', 'Twilight drone, 2 hours', 'NZ Herald, half page', 'Paid social posts', 'Coffee cart', '1,000 flyers',
    'Drone video 4K', 'Brochures x 200', 'Video 1.5 minutes',
    '2nd sign', '2 x signs', '2 signs', 'Flags x 4', '4 feather flags', '500 A4 brochures', 'A4 brochures x 200', 'A3 poster', 'DL flyers', '24 photos', '24 professional photos', '10 twilight photos', '10-second reel', '30 second video', '90 minute photo shoot',
    '10 day social boost', '2 week magazine ad', '8 page brochure', '16-page magazine', '1/4 page ad', '½ page ad', '3D floor plan', '360 degree photos', '3m flag', 'Banner 2.4 x 1.2 m', 'Sign 900mm x 600mm', 'Letters to 250 homes', 'Magazine, 15 March', 'Open home, 11.30am',
    'Twenty photos', 'Two hundred flyers', 'Fifty-five postcards', 'One more signboard', 'Stage 2 photos', '5 star styling', 'Styling for 3 rooms', '2 hour shoot', '60 day campaign', 'Drone 1.5 hours', 'Marching band', ''],
  held: ['Flag $85', 'Flag 85.00', 'Signs, 10% off', 'Ten per cent off', 'Plus GST', 'Admin fee', 'Commission', 'Flag 450', 'Flag 5 900', 'Flag 5k', 'Flag ＄８５', 'Flag, cost price', 'Two hundred dollars', '300 flyers for 450',
    '450 flyers, 95 each', 'Photo boards 85 each', 'Sign ninety five',
    'Sign 95', 'Sign, 95', 'Photo boards 85', 'Flyers 300', 'Flyers 300 95', '2 signs, 85 each', '2 signs at 95', '2 signs x 95', 'Signs 2 x 95', '2 x 95', 'Photos, 20', 'Twilight drone 2 hours x 95', 'Drone 150 hour', 'Drone 95 hr', 'Stylist 95 day', 'Video for social, 4K', 'Sign 2,50 photos', 'Drone, 95 per hour', 'Drone 95/hour', 'Stylist 450 day', 'Sign 360', 'Drone photos 4k', 'Drone 5 k', 'Two grand on styling', '10 grand',
    'Sign ninety-five', 'Flyers, two hundred and fifty', 'Signs, nine each', '300 flyers for fifty', 'Video, eleven hundred', '1,250', 'Video 1.2m', 'Banner 9.50', 'Sign nz95', 'NZD95 sign', 'Sign 80-95', 'Sign 25 marketing', '2 signs 450', 'Drone 1250, 2 hours', 'Brochures x 200, 450', 'Flag 95c', 'Herald half page 1250 ex', 'Sign 1 250', 'Video, half price', '¥900 flag'],
};
