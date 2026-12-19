CREATE TYPE "send_requests_statuses" AS ENUM('processing', 'completed', 'failed');--> statement-breakpoint
CREATE TABLE "send_requests" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
	"chat_id" uuid NOT NULL,
	"idempotency_key" uuid NOT NULL,
	"request_hash" text NOT NULL,
	"model" varchar NOT NULL,
	"status" "send_requests_statuses" DEFAULT 'processing'::"send_requests_statuses" NOT NULL,
	"user_message_id" uuid,
	"assistant_message_id" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"error_code" text,
	"error_status" smallint,
	"error_message" text,
	CONSTRAINT "uq_idempotency_key_and_chatId" UNIQUE("chat_id","idempotency_key")
);
--> statement-breakpoint
ALTER TABLE "send_requests" ADD CONSTRAINT "send_requests_chat_id_chats_id_fkey" FOREIGN KEY ("chat_id") REFERENCES "chats"("id") ON DELETE CASCADE;--> statement-breakpoint
ALTER TABLE "send_requests" ADD CONSTRAINT "send_requests_user_message_id_messages_id_fkey" FOREIGN KEY ("user_message_id") REFERENCES "messages"("id");--> statement-breakpoint
ALTER TABLE "send_requests" ADD CONSTRAINT "send_requests_assistant_message_id_messages_id_fkey" FOREIGN KEY ("assistant_message_id") REFERENCES "messages"("id");