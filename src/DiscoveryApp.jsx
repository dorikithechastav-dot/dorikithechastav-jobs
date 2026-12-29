import React, { useEffect, useMemo, useState } from "react";
import {
  ArrowRight,
  Bell,
  BriefcaseBusiness,
  Building2,
  ChevronDown,
  CircleHelp,
  Globe2,
  GraduationCap,
  Heart,
  Languages,
  LocateFixed,
  MapPin,
  Menu,
  Microscope,
  Search,
  Settings,
  ShieldAlert,
  Sparkles,
  Stethoscope,
  Users,
  X,
} from "lucide-react";

const categories = [
  { label: "Government", icon: Building2 },
  { label: "Private", icon: BriefcaseBusiness },
  { label: "Cooperative", icon: Users },
  { label: "International", icon: Globe2 },
  { label: "Research & Science", icon: Microscope },
  { label: "AI & Technology", icon: Sparkles },
  { label: "Healthcare", icon: Stethoscope },
  { label: "Education", icon: GraduationCap },
  { label: "NGOs & Nonprofits", icon: Heart },
  { label: "Skilled & Unskilled", icon: Settings },
];

const demoJobs = [
  { id: 1, title: "Public Service Assistant", company: "Sample Public Office", location: "Pune, India", education: "Bachelor's", category: "Government", type: "Full-time", tint: "gold" },
  { id: 2, title: "Junior Product Designer", company: "Sample Studio", location: "Bengaluru, India", education: "Bachelor's", category: "Private", type: "Full-time", tint: "blue" },
  { id: 3, title: "Community Research Intern", company: "Sample Foundation", location: "Remote · Worldwide", education: "High school", category: "NGOs & Nonprofits", type: "Internship", tint: "green" },
  { id: 4, title: "Customer Support Associate", company: "Sample Connect", location: "Hyderabad, India", education: "High school", category: "Private", type: "Full-time", tint: "plum" },
  { id: 5, title: "Content Research Assistant", company: "Sample Learning Lab", location: "Remote · Worldwide", education: "Bachelor's", category: "Research & Science", type: "Part-time", tint: "blue" },
  { id: 6, title: "Community Health Coordinator", company: "Sample Health Network", location: "Pune, India", education: "Bachelor's", category: "Healthcare", type: "Full-time", tint: "green" },
  { id: 7, title: "Learning Program Assistant", company: "Sample Learning Circle", location: "Chennai, India", education: "High school", category: "Education", type: "Part-time", tint: "gold" },
  { id: 8, title: "AI Data Quality Trainee", company: "Sample Technology Lab", location: "Remote · Worldwide", education: "Bachelor's", category: "AI & Technology", type: "Internship", tint: "plum" },
  { id: 9, title: "Cooperative Services Trainee", company: "Sample Community Cooperative", location: "Jaipur, India", education: "High school", category: "Cooperative", type: "Full-time", tint: "blue" },
  { id: 10, title: "International Programs Assistant", company: "Sample Global Initiative", location: "Remote · Worldwide", education: "Bachelor's", category: "International", type: "Full-time", tint: "green" },
  { id: 11, title: "Workshop Support Trainee", company: "Sample Skills Workshop", location: "Jaipur, India", education: "High school", category: "Skilled & Unskilled", type: "Full-time", tint: "gold" },
];

const navItems = [
  { label: "Home", icon: Globe2, target: "top" },
  { label: "Search", icon: Search, target: "search" },
  { label: "Categories", icon: BriefcaseBusiness, target: "categories" },
  { label: "Saved Jobs", icon: Heart, target: "jobs" },
  { label: "Job Requests", icon: CircleHelp, target: "job-requests" },
  { label: "Notifications", icon: Bell, target: "notifications" },
  { label: "Language", icon: Languages, target: "language" },
  { label: "Settings", icon: Settings, target: "settings" },
];

function BrandMark({ large = false }) {
  return (
    <svg
      className={`brand-mark${large ? " brand-mark-large" : ""}`}
      viewBox="0 0 48 48"
      role="img"
      aria-label="DORIKITHECHASTAV Jobs globe and job symbol"
    >
      <circle cx="24" cy="24" r="20" fill="none" stroke="currentColor" strokeWidth="1.7" />
      <ellipse cx="24" cy="24" rx="9" ry="20" fill="none" stroke="currentColor" strokeWidth="1.2" opacity=".8" />
      <path d="M5 24h38M8.2 15.5h31.6M8.2 32.5h31.6" fill="none" stroke="currentColor" strokeWidth="1.2" opacity=".8" />
      <path d="M16 21.3v-2a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2m-9-1h18v10H15z" fill="#101d36" stroke="#d7ad5b" strokeWidth="1.5" strokeLinejoin="round" />
      <path d="M21 25.3h3" stroke="#d7ad5b" strokeWidth="1.6" strokeLinecap="round" />
    </svg>
  );
}

function JobCard({ job, saved, onToggleSave, sponsored = false }) {
  return (
    <article className="job-card">
      <div className={`company-mark ${job.tint}`} aria-hidden="true">{job.company.slice(0, 2).toUpperCase()}</div>
      <div className="job-card-content">
        <div className="job-card-heading">
          <div>
            <p className="company-name">{job.company}</p>
            <h3>{job.title}</h3>
          </div>
          {!sponsored && (
            <button
              className={`save-button${saved ? " is-saved" : ""}`}
              onClick={() => onToggleSave(job.id)}
              aria-label={saved ? `Remove ${job.title} from saved jobs` : `Save ${job.title}`}
              aria-pressed={saved}
            >
              <Heart size={18} fill={saved ? "currentColor" : "none"} />
            </button>
          )}
        </div>
        <div className="job-details">
          <span><MapPin size={14} />{job.location}</span>
          <span><GraduationCap size={15} />{job.education}</span>
        </div>
        <div className="job-card-footer">
          <div className="job-tags">
            <span className="job-tag demo-tag">DEMO</span>
            {sponsored && <span className="job-tag sponsored-tag">SPONSORED DEMO</span>}
            <span className="job-tag">{job.type}</span>
          </div>
          <span className="posted-date">{job.category}</span>
        </div>
      </div>
    </article>
  );
}

function App() {
  const [query, setQuery] = useState("");
  const [location, setLocation] = useState("");
  const [education, setEducation] = useState("Any education");
  const [activeCategory, setActiveCategory] = useState("All Jobs");
  const [mode, setMode] = useState("Nearby Jobs");
  const [activeNav, setActiveNav] = useState("Home");
  const [savedJobs, setSavedJobs] = useState([]);
  const [menuOpen, setMenuOpen] = useState(false);
  const [splashVisible, setSplashVisible] = useState(true);
  const [gpsMessage, setGpsMessage] = useState("");
  const [language, setLanguage] = useState("English");

  useEffect(() => {
    const timer = window.setTimeout(() => setSplashVisible(false), 700);
    return () => window.clearTimeout(timer);
  }, []);

  const visibleJobs = useMemo(() => {
    const normalizedQuery = query.trim().toLowerCase();
    const normalizedLocation = location.trim().toLowerCase();
    return demoJobs.filter((job) => {
      const matchesQuery =
        !normalizedQuery ||
        `${job.title} ${job.company} ${job.category}`.toLowerCase().includes(normalizedQuery);
      const matchesLocation =
        !normalizedLocation || job.location.toLowerCase().includes(normalizedLocation);
      const matchesEducation = education === "Any education" || job.education === education;
      const matchesCategory = activeCategory === "All Jobs" || job.category === activeCategory;
      const matchesSaved = activeNav !== "Saved Jobs" || savedJobs.includes(job.id);
      return matchesQuery && matchesLocation && matchesEducation && matchesCategory && matchesSaved;
    });
  }, [activeCategory, activeNav, education, location, query, savedJobs]);

  function navigate(label) {
    const item = navItems.find((navItem) => navItem.label === label);
    setActiveNav(label);
    setMenuOpen(false);
    if (item?.target === "search") {
      document.getElementById("job-search")?.focus({ preventScroll: true });
    }
    document.getElementById(item?.target || "top")?.scrollIntoView({ behavior: "smooth", block: "start" });
  }

  function toggleSavedJob(id) {
    setSavedJobs((current) =>
      current.includes(id) ? current.filter((savedId) => savedId !== id) : [...current, id],
    );
  }

  function requestLocation() {
    if (!navigator.geolocation) {
      setGpsMessage("GPS is not available in this browser. You can enter a location manually.");
      return;
    }
    setGpsMessage("Waiting for your permission…");
    navigator.geolocation.getCurrentPosition(
      () => setGpsMessage("Permission granted for this visit. Distance matching awaits job-location data."),
      (error) => {
        const messages = {
          1: "Location permission was not granted. You can enter a location manually.",
          2: "Your location could not be determined. You can enter a location manually.",
          3: "Location request timed out. You can enter a location manually.",
        };
        setGpsMessage(messages[error.code] || "Location is unavailable. You can enter a location manually.");
      },
      { enableHighAccuracy: false, timeout: 8000, maximumAge: 60000 },
    );
  }

  function resetFilters() {
    setQuery("");
    setLocation("");
    setEducation("Any education");
    setActiveCategory("All Jobs");
  }

  const displayedJobs = visibleJobs;

  return (
    <div className="app-shell">
      {splashVisible && (
        <div className="splash-screen" role="status" aria-label="Loading DORIKITHECHASTAV Jobs">
          <BrandMark large />
          <strong>DORIKITHECHASTAV <span>Jobs</span></strong>
          <small>Powered by @dorikithechastav</small>
          <span className="splash-loader" />
        </div>
      )}

      <header className="site-header" id="top">
        <a className="brand" href="#top" onClick={(event) => { event.preventDefault(); navigate("Home"); }}>
          <BrandMark />
          <span className="brand-name">DORIKITHECHASTAV <b>Jobs</b></span>
        </a>
        <nav className="desktop-nav" aria-label="Main navigation">
          {navItems.slice(0, 4).map(({ label }) => (
            <button key={label} className={activeNav === label ? "nav-current" : ""} onClick={() => navigate(label)}>{label}</button>
          ))}
        </nav>
        <div className="menu-wrap">
          <button
            className="menu-toggle"
            aria-label={menuOpen ? "Close additional navigation" : "Open additional navigation"}
            aria-expanded={menuOpen}
            aria-controls="more-navigation"
            onClick={() => setMenuOpen((open) => !open)}
          >
            {menuOpen ? <X size={18} /> : <Menu size={18} />}
            <span className="menu-toggle-label">More</span>
            <ChevronDown size={14} />
          </button>
          {menuOpen && (
            <nav className="more-menu" id="more-navigation" aria-label="More navigation">
              {navItems.slice(4).map(({ label, icon: Icon }) => (
                <button key={label} onClick={() => navigate(label)}><Icon size={16} />{label}</button>
              ))}
            </nav>
          )}
        </div>
      </header>

      <main>
        <section className="hero">
          <div className="hero-inner">
            <div className="hero-copy">
              <span className="eyebrow"><span /> Find your next possibility</span>
              <h1>Work worth<br className="desktop-break" /> moving <em>toward.</em></h1>
              <p>Explore sample opportunities by location, education and the work that interests you.</p>
              <span className="hero-honesty"><ShieldAlert size={15} /> Demo experience · no live vacancy feed</span>
            </div>
            <div className="hero-emblem" aria-hidden="true">
              <div className="hero-orbit" />
              <BrandMark large />
              <span className="hero-spark">✦</span>
            </div>
          </div>
        </section>

        <section className="search-wrap" id="search" aria-label="Job discovery search">
          <div className="mode-tabs" role="group" aria-label="Job search scope">
            {["Nearby Jobs", "Worldwide Jobs"].map((item) => (
              <button
                key={item}
                className={mode === item ? "mode-active" : ""}
                aria-pressed={mode === item}
                onClick={() => setMode(item)}
              >
                {item === "Nearby Jobs" ? <MapPin size={16} /> : <Globe2 size={16} />}
                {item}
              </button>
            ))}
          </div>
          <div className="search-panel">
            <label className="search-field query-field" htmlFor="job-search">
              <Search size={19} />
              <span className="field-control">
                <span className="field-label">Keyword</span>
                <input id="job-search" type="search" placeholder="Role, organization, category" value={query} onChange={(event) => setQuery(event.target.value)} />
              </span>
            </label>
            <label className="search-field location-field" htmlFor="job-location">
              <MapPin size={18} />
              <span className="field-control">
                <span className="field-label">Location {mode === "Nearby Jobs" ? "· optional" : ""}</span>
                <input id="job-location" type="text" placeholder={mode === "Nearby Jobs" ? "Enter city or area" : "Country, city or remote"} value={location} onChange={(event) => setLocation(event.target.value)} />
              </span>
            </label>
            <label className="search-field education-field" htmlFor="job-education">
              <GraduationCap size={19} />
              <span className="field-control">
                <span className="field-label">Education</span>
                <select id="job-education" value={education} onChange={(event) => setEducation(event.target.value)}>
                  <option>Any education</option>
                  <option>High school</option>
                  <option>Bachelor&apos;s</option>
                </select>
              </span>
              <ChevronDown className="select-chevron" size={15} />
            </label>
            <button className="search-button" onClick={() => navigate("Search")}><Search size={16} />Search</button>
          </div>
          <div className="location-options">
            <button className="gps-button" onClick={requestLocation}><LocateFixed size={15} /> Use my location</button>
            <span>{gpsMessage || (mode === "Nearby Jobs" ? "Nearby is the default; location permission is optional." : "Search across regions using the location field.")}</span>
          </div>
        </section>

        <section className="content-section categories-section" id="categories">
          <div className="section-heading">
            <div><span className="section-kicker">EXPLORE BY FIELD</span><h2>Job categories</h2></div>
            <button className="text-link" onClick={() => { setActiveCategory("All Jobs"); navigate("Categories"); }}>All jobs <ArrowRight size={15} /></button>
          </div>
          <div className="category-grid">
            {categories.map(({ label, icon: Icon }) => (
              <button
                className={`category-card${activeCategory === label ? " category-active" : ""}`}
                key={label}
                aria-pressed={activeCategory === label}
                onClick={() => { setActiveCategory(activeCategory === label ? "All Jobs" : label); setActiveNav("Categories"); }}
              >
                <span className="category-icon"><Icon size={19} /></span>
                <span className="category-info"><b>{label}</b></span>
                <ArrowRight className="category-arrow" size={15} />
              </button>
            ))}
            <button className={`category-card all-category${activeCategory === "All Jobs" ? " category-active" : ""}`} aria-pressed={activeCategory === "All Jobs"} onClick={() => { setActiveCategory("All Jobs"); setActiveNav("Categories"); }}>
              <span className="category-icon"><BriefcaseBusiness size={19} /></span>
              <span className="category-info"><b>All Jobs</b></span>
              <ArrowRight className="category-arrow" size={15} />
            </button>
          </div>
        </section>

        <section className="content-section jobs-section" id="jobs">
          <div className="section-heading job-section-heading">
            <div>
              <span className="section-kicker">{activeNav === "Saved Jobs" ? "BOOKMARKED ON THIS VISIT" : "SAMPLE OPPORTUNITIES"}</span>
              <h2>{activeNav === "Saved Jobs" ? "Saved Jobs" : mode}</h2>
              <p className="section-subtitle">
                {mode === "Nearby Jobs"
                  ? "Nearby is a discovery mode only; DEMO listings are not distance-ranked."
                  : "Worldwide mode shows the available DEMO listings in this browser."}
              </p>
            </div>
            <button className="reset-button" onClick={resetFilters}><X size={14} />Clear filters</button>
          </div>
          <div className="active-filter-note" aria-live="polite">
            {activeCategory !== "All Jobs" ? `Category: ${activeCategory}` : "All categories"}
            {location.trim() ? ` · Location: ${location}` : ""}
            {education !== "Any education" ? ` · Education: ${education}` : ""}
          </div>
          <div className="jobs-list">
            {displayedJobs.map((job) => <JobCard key={job.id} job={job} saved={savedJobs.includes(job.id)} onToggleSave={toggleSavedJob} />)}
            {displayedJobs.length === 0 && (
              <div className="empty-state">
                <span className="empty-icon"><Search size={21} /></span>
                <h3>{activeNav === "Saved Jobs" ? "No saved jobs in this visit" : "No matching demo listings"}</h3>
                <p>Change your filters or browse all sample opportunities.</p>
                <button className="text-link" onClick={resetFilters}>Clear filters <ArrowRight size={15} /></button>
              </div>
            )}
          </div>
          <p className="demo-disclaimer"><ShieldAlert size={16} /><span><b>DEMO listings only.</b> Fictional examples; not real vacancies and not verified. No official application links are provided.</span></p>
        </section>

        <section className="content-section two-up-section" id="notifications">
          <div className="section-heading">
            <div><span className="section-kicker">OFFICIAL FEED · NOT CONNECTED</span><h2>Latest Official Notifications</h2></div>
            <Bell size={19} className="section-heading-icon" />
          </div>
          <div className="notice-empty"><Bell size={18} /><div><b>No official notifications to show</b><p>This demo is not connected to an official notifications feed. No notices are fabricated.</p></div></div>
        </section>

        <section className="content-section sponsored-section">
          <div className="section-heading">
            <div><span className="section-kicker">SAMPLE PLACEMENT · NOT PAID</span><h2>Sponsored Jobs</h2></div>
          </div>
          <p className="section-subtitle sponsored-intro">Demo content only. There are no advertisers or paid placements connected.</p>
          <div className="sponsored-card">
            <JobCard job={demoJobs[7]} saved={false} onToggleSave={() => {}} sponsored />
            <span className="placement-label">SPONSORED DEMO · NOT A REAL AD</span>
          </div>
        </section>

        <section className="content-section utility-grid">
          <article className="utility-card" id="job-requests">
            <span className="utility-icon"><CircleHelp size={18} /></span>
            <div><span className="section-kicker">BACKEND NOT CONNECTED</span><h2>Job Requests</h2><p>Request submission is not available in this preview. No personal details are collected.</p></div>
            <span className="coming-soon">Not available yet</span>
          </article>
          <article className="utility-card" id="language">
            <span className="utility-icon"><Languages size={18} /></span>
            <div><span className="section-kicker">LANGUAGE</span><h2>Display language</h2><label className="language-select" htmlFor="language-select">Current preview language<select id="language-select" value={language} onChange={(event) => setLanguage(event.target.value)}><option>English</option><option>Hindi · coming later</option><option>Spanish · coming later</option></select></label><p>Only English content is currently available; changing this control does not translate the page.</p></div>
          </article>
          <article className="utility-card" id="settings">
            <span className="utility-icon"><Settings size={18} /></span>
            <div><span className="section-kicker">PREVIEW SETTINGS</span><h2>Settings</h2><p>Reduced motion follows your device preference. Saved jobs remain in memory for this visit only.</p><span className="coming-soon">Accounts and preferences need backend</span></div>
          </article>
        </section>

        <section className="backend-note">
          <ShieldAlert size={17} />
          <p><b>Preview limitations:</b> Listings, search and filters run only against fictional in-browser demo data. Official feeds, distance ranking, accounts, job requests, notification delivery and translations need a backend.</p>
        </section>
      </main>

      <footer className="site-footer">
        <a className="footer-brand" href="#top" onClick={(event) => { event.preventDefault(); navigate("Home"); }}>
          <BrandMark /> <span>DORIKITHECHASTAV <b>Jobs</b></span>
        </a>
        <span className="powered-by">Powered by <b>@dorikithechastav</b></span>
        <span className="footer-note">Fictional demo listings · No backend connected</span>
      </footer>

      <nav className="bottom-nav" aria-label="Primary mobile navigation">
        {navItems.slice(0, 4).map(({ label, icon: Icon }) => (
          <button key={label} className={activeNav === label ? "nav-active" : ""} aria-current={activeNav === label ? "page" : undefined} onClick={() => navigate(label)}>
            <Icon size={18} /><span>{label}</span>
            {label === "Saved Jobs" && savedJobs.length > 0 && <span className="saved-count">{savedJobs.length}</span>}
          </button>
        ))}
        <button className={menuOpen ? "nav-active" : ""} aria-expanded={menuOpen} aria-controls="more-navigation" onClick={() => setMenuOpen((open) => !open)}><Menu size={18} /><span>More</span></button>
      </nav>
    </div>
  );
}

export default App;
