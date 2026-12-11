// Supabase connection for the RFP hub.
// The URL and publishable key are safe to be public: every table only answers signed-in team members.
// Leave url empty to open the hub in demo mode with sample data, saved nowhere.
// Set microsoft to true once the Azure (Microsoft) provider is set up in Supabase.
window.RFP_CFG = {
  url: 'https://fmwipzvycmffsugjgees.supabase.co',
  key: 'sb_publishable_5AI4a1RDezolTe1Gekd0uQ_rzXp1z3I',
  microsoft: false
};
