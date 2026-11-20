import { chat } from "./agent/providers/ollama.js";

const answer = await chat([
  { role: "user", content: "My name is Adilet, i am QA Engineer, and i am from Kazakhstan and i am 20 years old" },
  { role: "assistant", content: "Hello, Adilet!" },
  { role: "user", content: "What is my name?, What is my age?, What is my nationality?, Where from?" },
]);

console.log(answer.content);