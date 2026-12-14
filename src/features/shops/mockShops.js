/**
 * PHASE 2 DEMO DATA ONLY.
 * Synthetic sample content for UI development. Not real shops, not real availability,
 * not real contact information, and not connected to any backend.
 */
export const DEMO_DATA_NOTICE =
  'Demo data only. Shop details and availability shown here are sample information and are not live.';

export const mockShops = [
  {
    id: 'demo-shop-01',
    name: 'North Campus Print Corner',
    location: 'Sample Building A, Ground Floor',
    hours: 'Mon–Fri, 8:00 AM–5:00 PM (Asia/Manila)',
    services: ['Black & white printing', 'Color printing'],
    paperSizes: ['A4', 'Letter'],
    accepts: 'PDF only (demo listing)',
    availability: [
      { slot: '09:00–10:00 AM', status: 'Sample: slots available' },
      { slot: '10:00–11:00 AM', status: 'Sample: limited slots' },
      { slot: '11:00–12:00 PM', status: 'Sample: full' },
    ],
    note: 'Sample listing for layout and accessibility testing.',
  },
  {
    id: 'demo-shop-02',
    name: 'Library Copy Hub',
    location: 'Sample Library Wing, 2nd Floor',
    hours: 'Mon–Sat, 9:00 AM–6:00 PM (Asia/Manila)',
    services: ['Black & white printing'],
    paperSizes: ['A4'],
    accepts: 'PDF only (demo listing)',
    availability: [
      { slot: '01:00–02:00 PM', status: 'Sample: slots available' },
      { slot: '02:00–03:00 PM', status: 'Sample: slots available' },
      { slot: '03:00–04:00 PM', status: 'Sample: limited slots' },
    ],
    note: 'Sample listing. No real shop affiliation.',
  },
  {
    id: 'demo-shop-03',
    name: 'Gateway Print Studio',
    location: 'Sample Student Center, Unit 3',
    hours: 'Mon–Fri, 7:30 AM–4:30 PM (Asia/Manila)',
    services: ['Black & white printing', 'Color printing'],
    paperSizes: ['A4', 'Legal'],
    accepts: 'PDF only (demo listing)',
    availability: [
      { slot: '08:00–09:00 AM', status: 'Sample: limited slots' },
      { slot: '09:00–10:00 AM', status: 'Sample: full' },
      { slot: '10:00–11:00 AM', status: 'Sample: slots available' },
    ],
    note: 'Sample listing for responsive layout testing.',
  },
];

export function getMockShopById(id) {
  return mockShops.find((shop) => shop.id === id) || null;
}
