// The only file that changes when the app moves to a new home or a new database. Every other path in this folder is relative.
// The key below is the publishable (browser) key: it is safe to ship. Never put a secret key here.
window.CS_CONFIG = {
  name: 'Cornerstone',
  sbUrl: 'https://cimksrrmmbtauowrywlh.supabase.co',
  sbKey: 'sb_publishable_r5ciVqRkmhqATRrvkKYWww_tEZO3BJ9',
  mailFn: 'music-mail',   // the sign-in link and email queue function
  bucket: 'hub',          // private file store: SOP attachments and receipt photos
  version: '1.0.0'
};
