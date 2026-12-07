// Supabase project URLs and public (anon) keys. These are designed to be public;
// the database's security rules protect the data.
// The copy of the app served under /test/ uses the test project; everything else uses the live one.
(() => {
  const projects = {
    live: {
      supabaseUrl: "https://qgzbdfcpssmgvlwcnibn.supabase.co",
      supabaseAnonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFnemJkZmNwc3NtZ3Zsd2NuaWJuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY1MTgzNzAsImV4cCI6MjExMjA5NDM3MH0.8zMqFUv16j2C9ZDDWuiho9EZCS5h_qr8sgSpYV_TFPw"
    },
    test: {
      supabaseUrl: "",
      supabaseAnonKey: ""
    }
  };
  const env = /\/test\//.test(location.pathname) ? "test" : "live";
  window.NAME_SHUFFLE_CONFIG = { env, ...projects[env] };
})();
