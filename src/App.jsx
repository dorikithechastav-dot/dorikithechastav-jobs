import React, { useMemo, useState } from "react";
import {
  ArrowDownUp,
  ArrowRight,
  Bookmark,
  BriefcaseBusiness,
  Building2,
  Check,
  ChevronDown,
  GraduationCap,
  MapPin,
  Search,
  SlidersHorizontal,
  Sparkles,
} from "lucide-react";

const categories = [
  { label: "Government", icon: Building2, count: "12+" },
  { label: "Private", icon: BriefcaseBusiness, count: "24+" },
  { label: "Remote", icon: Sparkles, count: "08+" },
  { label: "Internship", icon: GraduationCap, count: "06+" },
];

const jobs = [
  {
    id: 1,
    title: "Public Service Assistant",
    company: "Sample Public Office",
    location: "Remote · India",
    category: "Government",
    education: "Bachelor's",
    type: "Full-time",
    posted: "2 days ago",
    initials: "SP",
    tint: "gold",
  },
  {
    id: 2,
    title: "Junior Product Designer",
    company: "Sample Studio",
    location: "Bengaluru, India",
    category: "Private",
    education: "Bachelor's",
    type: "Full-time",
    posted: "4 days ago",
    initials: "SS",
    tint: "blue",
  },
  {
    id: 3,
    title: "Community Research Intern",
    company: "Sample Foundation",
    location: "Remote · Worldwide",
    category: "Internship",
    education: "High school",
    type: "Internship",
    posted: "1 week ago",
    initials: "SF",
    tint: "green",
  },
  {
    id: 4,
    title: "Customer Support Associate",
    company: "Sample Connect",
    location: "Hyderabad, India",
    category: "Private",
    education: "High school",
    type: "Full-time",
    posted: "1 week ago",
    initials: "SC",
    tint: "plum",
  },
  {
    id: 5,
    title: "Content Research Assistant",
    company: "Sample Learning Lab",
    location: "Remote · Worldwide",
    category: "Remote",
    education: "Bachelor's",
    type: "Part-time",
    posted: "2 weeks ago",
    initials: "SL",
    tint: "blue",
  },
];

const educationOptions = ["Any education", "High school", "Bachelor's"];
const locations = ["Anywhere", "India", "Remote", "Bengaluru", "Hyderabad"];
const navigation = [
  { label: "Home", icon: Sparkles },
  { label: "Search", icon: Search },
  { label: "Categories", icon: SlidersHorizontal },
  { label: "Saved Jobs", icon: Bookmark },
];

function JobCard({ job, saved, onToggleSave }) {
  return (
    <article className="job-card">
      <div className={`company-mark ${job.tint}`} aria-hidden="true">
        {job.initials}
      </div>
      <div className="job-card-content">
        <div className="job-card-heading">
          <div>
            <p className="company-name">{job.company}</p>
            <h3>{job.title}</h3>
          </div>
          <button
            className={`save-button${saved ? " is-saved" : ""}`}
            onClick={() => onToggleSave(job.id)}
            aria-label={saved ? `Remove ${job.title} from saved jobs` : `Save ${job.title}`}
            aria-pressed={saved}
          >
            <Bookmark size={18} fill={saved ? "currentColor" : "none"} />
          </button>
        </div>
        <div className="job-details">
          <span>
            <MapPin size={14} /> {job.location}
          </span>
          <span>
            <GraduationCap size={15} /> {job.education}
          </span>
        </div>
        <div className="job-card-footer">
          <div className="job-tags">
            <span className="job-tag demo-tag">DEMO</span>
            <span className="job-tag">{job.type}</span>
          </div>
          <span className="posted-date">{job.posted}</span>
        </div>
      </div>
    </article>
  );
}

function App() {
  const [query, setQuery] = useState("");
  const [location, setLocation] = useState("Anywhere");
  const [education, setEducation] = useState("Any education");
  const [activeCategory, setActiveCategory] = useState("All");
  const [activeNav, setActiveNav] = useState("Home");
  const [savedJobs, setSavedJobs] = useState([]);

  const visibleJobs = useMemo(() => {
    const normalizedQuery = query.trim().toLowerCase();
    return jobs.filter((job) => {
      const matchesQuery =
        !normalizedQuery ||
        `${job.title} ${job.company} ${job.category}`.toLowerCase().includes(normalizedQuery);
      const matchesLocation =
        location === "Anywhere" ||
        job.location.toLowerCase().includes(location.toLowerCase());
      const matchesEducation = education === "Any education" || job.education === education;
      const matchesCategory = activeCategory === "All" || job.category === activeCategory;
      const matchesSaved = activeNav !== "Saved Jobs" || savedJobs.includes(job.id);
      return matchesQuery && matchesLocation && matchesEducation && matchesCategory && matchesSaved;
    });
  }, [activeCategory, activeNav, education, location, query, savedJobs]);

  function toggleSavedJob(id) {
    setSavedJobs((current) =>
      current.includes(id) ? current.filter((savedId) => savedId !== id) : [...current, id],
    );
  }

  function selectNavigation(label) {
    setActiveNav(label);
    if (label === "Categories") {
      document.getElementById("categories")?.scrollIntoView({ behavior: "smooth" });
    } else if (label === "Search") {
      document.getElementById("job-search")?.focus();
    } else if (label === "Home") {
      window.scrollTo({ top: 0, behavior: "smooth" });
    } else {
      document.getElementById("jobs")?.scrollIntoView({ behavior: "smooth" });
    }
  }

  return (
    <div className="app-shell">
      <header className="site-header">
        <a className="brand" href="#top" onClick={() => setActiveNav("Home")}>
          <span className="brand-symbol">D<span>.</span></span>
          <span className="brand-name">
            DORIKITHECHASTAV
            <small>JOBS</small>
          </span>
        </a>
        <div className="header-note">
          <span className="live-dot" />
          Your next chapter starts here
        </div>
        <a className="header-link" href="#jobs">
          Explore jobs <ArrowRight size={16} />
        </a>
      </header>

      <main id="top">
        <section className="hero">
          <div className="hero-inner">
            <div className="hero-copy">
              <span className="eyebrow"><span /> A smarter way to discover work</span>
              <h1>Find work that<br />moves <em>you forward.</em></h1>
              <p>
                Explore opportunities for every ambition. Start with a search and find your
                next possibility.
              </p>
              <div className="hero-proof">
                <span className="proof-icon"><Check size={15} /></span>
                Thoughtfully organized opportunities
              </div>
            </div>
            <div className="hero-art" aria-hidden="true">
              <div className="orbit orbit-one" />
              <div className="orbit orbit-two" />
              <div className="hero-spark spark-one">✦</div>
              <div className="hero-spark spark-two">✦</div>
              <div className="hero-card hero-card-main">
                <span className="hero-card-icon"><BriefcaseBusiness size={23} /></span>
                <span className="hero-card-lines"><i /><i /><i /></span>
                <span className="hero-card-pill" />
              </div>
              <div className="hero-card hero-card-float">
                <span className="float-check"><Check size={14} /></span>
                <span><b>New possibilities</b><small>Waiting to be discovered</small></span>
              </div>
            </div>
          </div>
          <div className="hero-bottom-line" />
        </section>

        <section className="search-wrap" aria-label="Find a job">
          <div className="search-panel">
            <label className="search-field query-field" htmlFor="job-search">
              <Search size={20} />
              <span className="field-control">
                <span className="field-label">What are you looking for?</span>
                <input
                  id="job-search"
                  type="search"
                  placeholder="Role, organization, or keyword"
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                />
              </span>
            </label>
            <label className="search-field select-field">
              <MapPin size={19} />
              <span className="field-control">
                <span className="field-label">Location</span>
                <select value={location} onChange={(event) => setLocation(event.target.value)}>
                  {locations.map((item) => <option key={item}>{item}</option>)}
                </select>
              </span>
              <ChevronDown className="select-chevron" size={16} />
            </label>
            <label className="search-field select-field education-field">
              <GraduationCap size={20} />
              <span className="field-control">
                <span className="field-label">Education</span>
                <select value={education} onChange={(event) => setEducation(event.target.value)}>
                  {educationOptions.map((item) => <option key={item}>{item}</option>)}
                </select>
              </span>
              <ChevronDown className="select-chevron" size={16} />
            </label>
            <button className="search-button" onClick={() => {
              setActiveNav("Search");
              document.getElementById("jobs")?.scrollIntoView({ behavior: "smooth" });
            }}>
              <Search size={17} /> Find jobs
            </button>
          </div>
          <p className="search-hint"><Sparkles size={14} /> Browse the demo experience — listings are examples only.</p>
        </section>

        <section className="content-section categories-section" id="categories">
          <div className="section-heading">
            <div>
              <span className="section-kicker">EXPLORE YOUR OPTIONS</span>
              <h2>Find your kind of work</h2>
            </div>
            <button className="text-link" onClick={() => setActiveCategory("All")}>
              View all categories <ArrowRight size={16} />
            </button>
          </div>
          <div className="category-grid">
            {categories.map(({ label, icon: Icon, count }) => (
              <button
                className={`category-card${activeCategory === label ? " category-active" : ""}`}
                key={label}
                onClick={() => {
                  setActiveCategory(activeCategory === label ? "All" : label);
                  setActiveNav("Categories");
                  document.getElementById("jobs")?.scrollIntoView({ behavior: "smooth" });
                }}
              >
                <span className="category-icon"><Icon size={20} /></span>
                <span className="category-info"><b>{label}</b><small>{count} demo roles</small></span>
                <ArrowRight className="category-arrow" size={17} />
              </button>
            ))}
          </div>
        </section>

        <section className="content-section jobs-section" id="jobs">
          <div className="section-heading job-section-heading">
            <div>
              <span className="section-kicker">A PLACE TO BEGIN</span>
              <h2>{activeNav === "Saved Jobs" ? "Your saved jobs" : "Featured opportunities"}</h2>
              <p className="section-subtitle">
                {activeNav === "Saved Jobs"
                  ? "Jobs you bookmark will be collected here on this device."
                  : "A few sample listings to explore the experience."}
              </p>
            </div>
            <button className="sort-button" onClick={() => {
              setQuery("");
              setLocation("Anywhere");
              setEducation("Any education");
              setActiveCategory("All");
            }}>
              <ArrowDownUp size={16} /> Reset filters
            </button>
          </div>
          <div className="jobs-list">
            {visibleJobs.map((job) => (
              <JobCard
                key={job.id}
                job={job}
                saved={savedJobs.includes(job.id)}
                onToggleSave={toggleSavedJob}
              />
            ))}
            {visibleJobs.length === 0 && (
              <div className="empty-state">
                <span className="empty-icon"><Search size={22} /></span>
                <h3>No matching demo listings</h3>
                <p>Try changing a filter, or browse all sample opportunities.</p>
                <button className="text-link" onClick={() => {
                  setQuery("");
                  setLocation("Anywhere");
                  setEducation("Any education");
                  setActiveCategory("All");
                  if (activeNav === "Saved Jobs") setActiveNav("Home");
                }}>
                  Clear filters <ArrowRight size={16} />
                </button>
              </div>
            )}
          </div>
          <div className="demo-disclaimer">
            <span className="disclaimer-mark">i</span>
            <p><b>Demo listings only.</b> These sample roles are fictional and are not real vacancies. Always confirm opportunities directly with an official employer.</p>
          </div>
        </section>

        <section className="closing-banner">
          <div className="closing-star">✦</div>
          <div>
            <span className="section-kicker">YOUR JOURNEY, YOUR WAY</span>
            <h2>Big things begin with a search.</h2>
          </div>
          <button onClick={() => {
            setActiveNav("Search");
            document.getElementById("job-search")?.focus();
            window.scrollTo({ top: 0, behavior: "smooth" });
          }}>
            Start exploring <ArrowRight size={17} />
          </button>
        </section>
      </main>

      <footer className="site-footer">
        <a className="footer-brand" href="#top">DORIKITHECHASTAV <span>Jobs</span></a>
        <span className="powered-by">Powered by <b>@dorikithechastav</b></span>
        <span className="footer-note">A job discovery demo experience</span>
      </footer>

      <nav className="bottom-nav" aria-label="Main navigation">
        {navigation.map(({ label, icon: Icon }) => (
          <button
            key={label}
            className={activeNav === label ? "nav-active" : ""}
            aria-current={activeNav === label ? "page" : undefined}
            onClick={() => selectNavigation(label)}
          >
            <Icon size={19} />
            <span>{label}</span>
            {label === "Saved Jobs" && savedJobs.length > 0 && (
              <span className="saved-count">{savedJobs.length}</span>
            )}
          </button>
        ))}
      </nav>
    </div>
  );
}

export default App;
