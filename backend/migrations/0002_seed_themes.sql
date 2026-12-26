INSERT INTO anime_themes (
    id, name, tagline, primary_color, accent_color, surface_color, banner_gradient_start, banner_gradient_end, badge_label
) VALUES
(
    'cyber-shinobi',
    'Cyber Shinobi',
    'Neon rooftops, stealthy savings, and electric focus.',
    '#7C3AED',
    '#22D3EE',
    '#12131F',
    '#31105E',
    '#0E7490',
    'SHINOBI'
),
(
    'crimson-spirit',
    'Crimson Spirit',
    'High-energy flame aesthetics for aggressive wealth builders.',
    '#EF4444',
    '#F59E0B',
    '#1A1114',
    '#7F1D1D',
    '#B45309',
    'BLAZE'
),
(
    'moonlight-alchemy',
    'Moonlight Alchemy',
    'Midnight indigo & silver starlight for balanced budgets.',
    '#6366F1',
    '#E879F9',
    '#111322',
    '#1E1B4B',
    '#701A75',
    'ARCANE'
),
(
    'sakura-blade',
    'Sakura Blade',
    'Crisp blossom pink over obsidian steel.',
    '#EC4899',
    '#FB7185',
    '#18111B',
    '#831843',
    '#4C1D95',
    'BLOSSOM'
),
(
    'emerald-mecha',
    'Emerald Mecha',
    'Tactical HUD green with clean cybernetic precision.',
    '#10B981',
    '#34D399',
    '#0F1716',
    '#064E3B',
    '#0F766E',
    'UNIT-01'
),
(
    'astral-ronin',
    'Astral Ronin',
    'Golden amber & deep cosmos for disciplined trackers.',
    '#F59E0B',
    '#38BDF8',
    '#141418',
    '#78350F',
    '#0C4A6E',
    'RONIN'
)
ON CONFLICT (id) DO NOTHING;
