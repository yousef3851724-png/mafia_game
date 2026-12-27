import { TinyFish } from "@tiny-fish/sdk";

const client = new TinyFish();

const stream = await client.agent.stream({
  url: "https://news.ycombinator.com/jobs",
  goal: "Extract the first 15 job postings. Return a JSON array with title, url, and posted date."
});

for await (const event of stream) {
  console.log(event);
}
