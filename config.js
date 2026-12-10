// Supabase connection for the RFP hub.
// The URL and publishable key are safe to be public: every table only answers signed-in team members.
// Leave url empty to open the hub in demo mode with sample data, saved nowhere.
// Set microsoft to true once the Azure (Microsoft) provider is set up in Supabase.
window.RFP_CFG = {
  url: '',
  key: '',
  microsoft: false
};
