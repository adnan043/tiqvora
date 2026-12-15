/**
 * The site's own words: navigation, home and about copy.
 *
 * Edit freely. The site's NAME and LOGO are not here: they come from the
 * platform (`GET /site-api/site`), so a rename in the dashboard shows
 * up without a Publish. Use `{name}` in any string below for the site name.
 */

/**
 * The name shown when the platform has none (local dev, or the platform is
 * unreachable). Live, the name set in the dashboard wins.
 */
export const FALLBACK_NAME = 'Tiqvora';

/** Search and social basics. The NAME comes from the platform (above). */
export const SITE = {
  /** One sentence: the meta description of pages that have none of their own. Use `{name}`. */
  description: 'Answers, guides and help from the {name} team: search the help center, ask the assistant or reach a person.',
  /** One short line under the logo in the footer. Use `{name}` if you like. */
  tagline: 'Guides, an assistant, and a team to help when you need it.',
  /** `en`, `fr`, … : the page language (screen readers, search engines). */
  lang: 'en',
  /**
   * The address search engines should treat as THE address (canonical URLs,
   * sitemap, social cards): set it to the custom domain once the owner has one
   * (`https://www.example.com`, no trailing slash). Empty = the address
   * The platform gives the site (`SITE_URL`, src/lib/seo.ts).
   */
  url: '',
};

export interface NavItem {
  label: string;
  href: string;
  /**
   * `false` for a page rendered on every visit (SSR): it is
   * private (`no-store`), so fetching it ahead would be wasted. Every other
   * item is prerendered and prefetched as soon as the nav is on screen.
   */
  prefetch?: false;
}

/**
 * Top navigation. Every href is a page of THIS site (`/`, `/help/`, `/blog/`,
 * `/about/`, `/dashboard`, `/account/…`): plain links.
 */
export const NAV: NavItem[] = [
  {label: 'Home', href: '/'},
  // The help center's home is rendered on every visit (SSR): no prefetch.
  {label: 'Help', href: '/help/', prefetch: false},
  {label: 'Blog', href: '/blog/'},
  {label: 'About', href: '/about/'},
];

/**
 * The home page, top to bottom (`src/pages/index.astro`): the product's landing page.
 * Each block is one section; reorder or drop freely. Use `{name}` for the site name.
 * No invented reviews, customers or numbers: the drawings on the page are marked as
 * examples.
 *
 * `demo.chapters` are the four chapters of the chat demo under the hero (an animated
 * drawing of the real widget and inbox). The words INSIDE the drawing are in the page.
 */
export const HOME = {
  meta: {
    description:
      '{name} answers your customers from your own help articles, shows its sources, and hands anything tricky to your team in one shared inbox.',
  },
  hero: {
    /** The small pill above the title (it jumps to the demo). */
    announce: {badge: 'New', text: 'Watch a chat go from question to solved'},
    /** The title; `accent` is drawn in the brand gradient on its own line. */
    title: 'Customer support that',
    accent: 'answers itself',
    body: '{name} answers your customers from your own help articles, shows where every answer came from, and passes anything tricky to your team in one shared inbox.',
    primary: 'Watch how it works',
    ask: 'Try the assistant',
    help: 'Visit the help center',
    points: ['Answers only from your articles', 'Says when it isn’t sure', 'A person is one click away'],
  },
  demo: {
    eyebrow: 'How a chat works',
    title: 'From first question',
    accent: 'to solved',
    body: 'Four steps, start to finish. Pick a chapter, or let it play.',
    chapters: [
      {title: 'Ask', body: 'A customer asks in the chat on your site. No account needed.'},
      {title: 'Answer', body: 'The assistant answers from your articles and links its sources.'},
      {title: 'Hand off', body: 'When it can’t help, it says so and passes the chat to your team.'},
      {title: 'Solve', body: 'Your team replies from one inbox, with a drafted reply to start from.'},
    ],
  },
  pillars: [
    {icon: 'book-open', title: 'Help center', body: 'Guides your customers can search, by topic.'},
    {icon: 'sparkles', title: 'AI assistant', body: 'Answers from those guides, around the clock.'},
    {icon: 'inbox', title: 'Shared inbox', body: 'Every hand-off in one place for your team.'},
  ],
  features: {
    eyebrow: 'Features',
    title: 'Everything support needs,',
    accent: 'in one place',
    body: 'Write your answers once. Your help center, the assistant and your team all use them.',
    items: {
      sources: {title: 'Answers with sources', body: 'Every reply links the articles it came from, so customers can check, and so can you.'},
      search: {title: 'A help center people can search', body: 'Topics, articles and a search that finds the right guide in a few words.'},
      files: {title: 'Bring the docs you already have', body: 'Upload PDF, Word, Markdown or text files. Each becomes a draft article to review.'},
      inbox: {title: 'One inbox for the whole team', body: 'Assign, reply, add private notes and keep every hand-off moving, with the customer’s chat attached.'},
      suggest: {title: 'Suggest reply', body: 'A first draft from your articles, ready to edit and send.'},
      health: {title: 'See what’s missing', body: 'Questions the assistant couldn’t answer, so you know what to write next.'},
      lab: {title: 'Test before customers do', body: 'Ask the assistant anything in the Test Lab and see which articles it used.'},
    },
  },
  insights: {
    eyebrow: 'Analytics',
    title: 'Know what’s working',
    body: 'See how many questions came in, how many were solved, and which answers customers found helpful.',
    points: [
      {title: 'Solved, week by week', body: 'Created and solved conversations at a glance.'},
      {title: 'Confirmed or assumed', body: 'Whether the customer said it was solved, or simply went quiet.'},
      {title: 'Ratings on replies', body: 'A thumbs up or down on answers, so weak articles stand out.'},
    ],
  },
  trust: {
    eyebrow: 'Honest by design',
    title: 'An assistant you can trust with your customers',
    items: [
      {icon: 'book-open', title: 'Only your articles', body: 'It answers from what you published. Nothing made up.'},
      {icon: 'file', title: 'Shows its sources', body: 'Links to the articles behind every answer.'},
      {icon: 'info', title: 'Says when it isn’t sure', body: 'No confident guesses. It tells the customer.'},
      {icon: 'headset', title: 'A person is one click away', body: '“Talk to a person” is in every chat.'},
    ],
  },
  blog: {eyebrow: 'Blog', title: 'Latest from the blog', link: 'All posts', empty: 'No posts yet', emptyBody: 'New posts will appear here. Check back soon.'},
  faq: {
    eyebrow: 'FAQ',
    title: 'Questions, answered',
    body: 'How the help center, the assistant and your team work together.',
    items: [
      {
        q: 'Where do the assistant’s answers come from?',
        a: 'From the articles in your help center. It reads them to answer and links the ones it used, so every reply can be checked.',
      },
      {
        q: 'What happens when it doesn’t know?',
        a: 'It says so instead of guessing, and offers “Talk to a person”. The question arrives in your team’s inbox with the chat so far.',
      },
      {
        q: 'Can I use the documents I already have?',
        a: 'Yes. Upload PDF, Word, Markdown or text files and each one becomes a draft article you review before it goes live. You can also import articles from Markdown or CSV.',
      },
      {
        q: 'Do customers need an account?',
        a: 'Not to read articles or ask the assistant. To send a message to the team they sign in, so you know where to reply.',
      },
      {
        q: 'How do I know the assistant is doing a good job?',
        a: 'Try any question in the Test Lab first. Afterwards, analytics show ratings on replies and the questions it couldn’t answer.',
      },
    ],
  },
  cta: {
    title: 'See it answer a real question',
    body: 'Open the chat and ask anything. It answers from this help center, just like it will from yours.',
    ask: 'Try the assistant',
    help: 'Visit the help center',
  },
};

export const ABOUT = {
  title: 'About {name}',
  lede: 'Who we are, and why we do this.',
  sections: [
    {
      heading: 'Our story',
      body: '{name} started with a simple idea: good things are easier together. Replace this text with your own story.',
    },
    {
      heading: 'What you will find here',
      body: 'A help center with answers to common questions, an assistant that answers from it, a person when you need one, and a blog with practical guides.',
    },
    {
      heading: 'How to get help',
      body: 'Search the help center or read the blog. Everyone is welcome.',
    },
  ],
};

/** Fill `{name}` with the site's name. */
export function withName(text: string, name: string): string {
  return text.replaceAll('{name}', name);
}
