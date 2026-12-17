class WisperEventPublisher
  include Wisper::Publisher

  def publish(event)
    broadcast(:lending_event, event)
  end
end
