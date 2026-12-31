# Domain

[← Roadmap](../../ROADMAP.md) · Milestone 0 · See also [Website](website.md)

**Status:** the website uses **`talkeo.chiranjibi.me`**, which costs nothing extra. The bundle ID is still open. Buying `gettalkeo.com`, compared below, is only worth it if Talkeo outgrows the subdomain. Decide that before the first signed release.

| To decide | Value |
|---|---|
| Domain | `talkeo.chiranjibi.me` |
| Bundle ID | Open. Suggested: `me.chiranjibi.talkeo` |
| Update feeds | `updates.<domain>`. `<domain>` means `talkeo.chiranjibi.me` in every plan |

**All of this page is owner work.** An agent only fills in the final values. The domain is needed before the first signed Mac release, because two things in it are hard to change:

- **The bundle ID.** Changing it makes every user give the permissions again.
- **The update address.** Installed apps keep asking the address they were built with.

## Check the name first

Do this before spending money on the name. No trademark search has been done.

On 31 December 2026, `talkeo.com`, `.app`, `.ai`, `.dev`, `.net` and `.xyz` were taken. At least four sites already use the name, some for related products: `talkeo.ai` (language practice), `talkeo.dev` (voice notes), `talkeo.vercel.app` (phone calls) and `talkeo.ru` (meeting summaries). Changing the name after launch would cost the domain, the bundle ID and everyone's permissions.

- [ ] Search the trademark databases of the main markets, for example [WIPO](https://branddb.wipo.int/), [USPTO](https://www.uspto.gov/trademarks/search) and [EUIPO](https://www.tmdn.org/tmview/)
- [ ] Decide: keep the name, or change it now while that is cheap

## What it costs

Checked on 31 December 2026, in US dollars before tax. "Appeared free" is no guarantee until it is bought.

| Domain | Status | [Porkbun](https://porkbun.com/products/domains): first year / renewal | [Cloudflare](https://cfdomainpricing.com/): first year / renewal |
|---|---|---|---|
| **`gettalkeo.com`** | Appeared free | **$11.81 / $11.81** | $11.17 / $11.17 |
| `gettalkeo.app` | Appeared free | $8.75 / $14.93 | $8.20 / $14.20 |
| `talkeo.org` | Appeared free | $7.98 / $11.84 | Not checked |
| `talkeo.sh` | Appeared free | $31.20 / $46.65 | $45 / $45 |
| `talkeo.app` | **Taken** | – | – |

The Cloudflare prices come from an unofficial tracker, so confirm them at checkout. **Compare renewal prices, not the first year.** Porkbun is a good default, because it works with any DNS. A domain bought at Cloudflare has to use Cloudflare's DNS.

## Can it be free?

Only as a subdomain, or for the first year. That is fine for testing, not for update feeds.

| Option | Verdict |
|---|---|
| `gettalkeo.vercel.app` | Appeared free. **Good for testing** |
| `talkeo.vercel.app` | Taken by another product |
| `chiranz.github.io/talkeo` | Backup, with GitHub Pages |
| [`is-a.dev`](https://github.com/is-a-dev/register/blob/main/TERMS_OF_SERVICE.md), [`eu.org`](https://nic.eu.org/policy.html) | Run by volunteers, no guarantee. Not as the main address |
| [GitHub Student Developer Pack](https://education.github.com/pack) | Students only, first year only |
| [Vercel Pro offer](https://vercel.com/docs/domains/free-domain-with-pro) | First year of some endings, not `.com`. Only useful if Pro is needed anyway |
| `.tk`, `.cf`, `.gq` | **Avoid.** [No longer free](https://domainincite.com/31821-freenom-is-back-but-no-longer-free), linked with spam, and [millions of names stopped working](https://netcraft.com/blog/cloudflare-loses-22-of-its-domains-in-freenom-tk-shutdown) |

## Buy it

- [ ] Turn on two-step login at the registrar
- [ ] Turn on automatic renewal and the transfer lock. If the domain is lost, so are the updates
- [ ] Turn on WHOIS privacy
- [ ] Set up an address such as `hello@<domain>` for the privacy page. Email forwarding is enough

## Connect it to Vercel

The Vercel projects have to exist first. See [Vercel setup](website.md#vercel-setup).

1. In the website project, open **Settings → Domains** and [add the domain](https://vercel.com/docs/domains/working-with-domains/add-a-domain). Add `www.<domain>` too and redirect it to the main one.
2. At the registrar, create the records Vercel shows: an A record for the main domain, a CNAME for `www`. Copy the values from Vercel, not from a guide.
3. In the `talkeo-updates` project, add `updates.<domain>` and its CNAME record.
4. Redirect the website's `vercel.app` address to the domain.
5. Wait for the certificates, which Vercel creates by itself.

## Acceptance

- [ ] The name check is done and the result is noted here
- [ ] Domain and bundle ID are filled in above
- [ ] `https://<domain>` shows the site, and `www` and the `vercel.app` address lead to it
- [ ] `https://updates.<domain>/appcast.xml` answers over HTTPS without a redirect, once the first feed is deployed
- [ ] Automatic renewal and two-step login are on
