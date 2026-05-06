// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import starlightThemeNova from 'starlight-theme-nova';

// https://astro.build/config
export default defineConfig({
	integrations: [
		starlight({
			title: 'Kiri',
			plugins: [starlightThemeNova()],
			sidebar: [
				{
					label: 'User Guides',
					items: [
						{ label: 'Getting Started', slug: 'guides/getting-started' },
						{ label: 'Argument Parsing', slug: 'guides/argument-parsing' },
						{ label: 'Text Styling', slug: 'guides/text-styling' },
						{ label: 'Interactive Prompts', slug: 'guides/interactive-prompts' },
					],
				},
				{
					label: 'API Reference (Standard Library)',
					link: '/api/index.html',
					attrs: { target: '_blank' },
				},
			],
		}),
	],
});
